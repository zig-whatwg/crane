//! Selector parsing: Selectors 4 section 16's grammar over CSS Syntax 3
//! tokens (tokenizer.zig).
//!
//! Spec: https://drafts.csswg.org/selectors-4/#grammar (specs/w3c/
//! selectors-4.md, Editor's Draft of 18 September 2026) and CSS Syntax 3
//! 5.4.1 "parse something according to a CSS grammar": the whole input is
//! tokenized, blocks are matched ("[", "(" and functions, each closed by its
//! own closing token or by the end of the input - an unclosed construct is a
//! parse error, not a failure), and the grammar is matched against the
//! tokens.
//!
//! DOM declares no namespace prefixes; stylesheet callers supply a borrowed
//! namespace resolver. DOM's `*|E` and `|E` remain the namespace forms
//! that can be valid, and any named prefix is an undeclared one: the
//! selector is invalid (Selectors 4 3.9).
//!
//! Ownership: names and values are slices of the input as written, or - when
//! an escape had to be decoded or a name lowercased - of strings the
//! outermost SelectorList owns (`SelectorList.strings`). Either way the AST
//! lives no longer than the input and the list.

const std = @import("std");
const invariant = @import("invariant");
const infra = @import("infra");
const Allocator = std.mem.Allocator;
const tokenizer_mod = @import("tokenizer.zig");
const Tokenizer = tokenizer_mod.Tokenizer;
const Token = tokenizer_mod.Token;
const AncestorHashes = infra.AncestorHashes;
const context = @import("context.zig");
const MatchResult = context.MatchResult;

// ============================================================================
// AST Node Types
// ============================================================================

/// A selector list: complex selectors, comma-separated in the source.
pub const SelectorList = struct {
    selectors: []ComplexSelector,
    allocator: Allocator,
    /// The decoded and lowercased strings the AST points into. Only the
    /// outermost list of a parse owns any; nested lists' are empty.
    strings: [][]u8 = &.{},

    /// Null for parsed/unique roots. Both immutable parent views point
    /// to their sole shared owner; the view is never separately destroyed.
    shared_owner: ?*@import("nesting.zig").SharedList = null,

    /// Whether a :has() in this list is evaluated on another element than
    /// the one the list is matched against (ComplexSelector.has_outside_subject), with
    /// `subject` false when the list itself is matched against other
    /// elements. The positions dom.selector_matching's StateReads.non_subject
    /// counts in style matching.
    pub fn hasOutsideSubject(self: *const SelectorList, subject: bool) bool {
        for (self.selectors) |*complex| {
            if (complex.hasOutsideSubject(subject)) return true;
        }
        return false;
    }

    /// Whether a DOM query matching this list keeps its :has() results
    /// (ComplexSelector.has_outside_subject, set at the parse): one load a
    /// complex selector.
    pub fn keepsHasResults(self: *const SelectorList) bool {
        for (self.selectors) |*complex| {
            if (complex.has_outside_subject) return true;
        }
        return false;
    }

    pub fn compoundHasOutsideSubject(compound: *const CompoundSelector, subject: bool) bool {
        for (compound.simple_selectors) |*simple| switch (simple.*) {
            .PseudoClass => |*pseudo| switch (pseudo.kind) {
                .Has => if (!subject) return true,
                .Is, .Where, .Not => |argument| if (argument.hasOutsideSubject(subject)) return true,
                .NthChild, .NthLastChild => |pattern| if (pattern.of) |of| if (of.hasOutsideSubject(false)) return true,
                .Host => |argument| if (argument) |host| if (host.hasOutsideSubject(false)) return true,
                else => {},
            },
            else => {},
        };
        return false;
    }

    pub fn deinit(self: *SelectorList) void {
        invariant.assert(self.shared_owner == null, @src());
        self.deinitContents();
    }

    /// The single release dispatch for every initialized boxed list.
    /// Shared and unique ownership are disjoint by construction.
    pub fn releaseBoxed(self: *SelectorList) void {
        if (self.shared_owner) |owner| {
            owner.unref();
        } else {
            const allocator = self.allocator;
            self.deinit();
            allocator.destroy(self);
        }
    }

    /// Only the owner's zero-count path may destroy shared contents.
    pub fn deinitSharedContents(self: *SelectorList, owner: *@import("nesting.zig").SharedList) void {
        invariant.assert(self.shared_owner == owner and owner.refs == 0, @src());
        self.deinitContents();
    }

    fn deinitContents(self: *SelectorList) void {
        for (self.selectors) |*selector| {
            selector.deinit();
        }
        self.allocator.free(self.selectors);
        for (self.strings) |s| self.allocator.free(s);
        if (self.strings.len != 0) self.allocator.free(self.strings);
    }
};

/// CSS Specificity (a, b, c) tuple per Selectors Level 4
/// a = ID selectors count
/// b = class selectors + attribute selectors + pseudo-classes count
/// c = type selectors + pseudo-elements count
pub const Specificity = struct {
    id: u32 = 0, // a
    class: u32 = 0, // b
    element: u32 = 0, // c

    /// Compare two specificities
    /// Returns: .lt (less), .eq (equal), .gt (greater)
    pub fn compare(self: Specificity, other: Specificity) std.math.Order {
        if (self.id != other.id) return std.math.order(self.id, other.id);
        if (self.class != other.class) return std.math.order(self.class, other.class);
        return std.math.order(self.element, other.element);
    }

    /// Add two specificities together
    pub fn add(self: Specificity, other: Specificity) Specificity {
        return Specificity{
            .id = self.id + other.id,
            .class = self.class + other.class,
            .element = self.element + other.element,
        };
    }

    /// Return maximum of two specificities
    pub fn max(self: Specificity, other: Specificity) Specificity {
        return if (self.compare(other) == .gt) self else other;
    }
};

/// Backtracking analysis information for a complex selector.
///
/// Determines optimal restart points when matching fails, following
/// Firefox's Stylo computeBacktrackingInformation() approach.
pub const BacktrackingInfo = struct {
    /// Whether descendant combinators exist (enables descendant restart).
    has_descendant_combinator: bool = false,

    /// Whether sibling combinators exist (enables sibling restart).
    has_sibling_combinator: bool = false,

    /// Index of first descendant combinator (for restart position).
    /// null if no descendant combinator exists.
    first_descendant_index: ?usize = null,

    /// Index of first sibling combinator (for restart position).
    /// null if no sibling combinator exists.
    first_sibling_index: ?usize = null,

    /// Whether the selector can potentially benefit from ID fast-rejection.
    /// True if there's an ID selector in ancestor compounds.
    has_ancestor_id: bool = false,
};

/// Complex selector (combinator chain)
///
/// ## Storage Order: Right-to-Left (RTL)
///
/// Selectors are stored in **matching order** (right-to-left) for cache efficiency.
/// This matches Firefox's Stylo implementation.
///
/// Example: "div > p.active"
/// - `compound` = "p.active" (rightmost - subject element)
/// - `combinators` = [{Child, "div"}] (going toward ancestors)
///
/// For matching, iterate `combinators` forward:
/// 1. Match element against `compound`
/// 2. For each combinator pair, find ancestor/sibling matching the compound
pub const ComplexSelector = struct {
    /// The rightmost (subject) compound selector.
    /// This is what we match first against the target element.
    compound: CompoundSelector,

    /// Combinator chain going right-to-left (toward ancestors).
    /// Each pair is {combinator, compound} where compound is to the LEFT of combinator.
    combinators: []CombinatorPair,

    allocator: Allocator,

    /// A relative selector (Selectors 4 3.4, in :has()): anchored at an
    /// element by `initial_combinator`, the descendant combinator when none
    /// is written.
    is_relative: bool = false,

    /// A :has() of this selector is evaluated on another element than the
    /// one the selector is matched against - in a compound left of a
    /// combinator, or in an argument matched against other elements
    /// (:nth-child(of S), :host(S)): a DOM query keeps that :has()'s results
    /// for the call (dom.selector_matching QueryHas; GitHub #622). Set by
    /// `Parser.parse` on the outermost list's selectors, once per parse, so a
    /// query reads a field instead of walking its list every call (the walk
    /// read 93 instructions on closest('article.card'), [ruling has1-12]).
    /// Beside is_relative in the struct's padding: no byte of any parsed
    /// list ([ruling has1-13]; a test pins it).
    has_outside_subject: bool = false,

    /// For relative selectors, the initial combinator
    initial_combinator: ?Combinator = null,

    /// Precomputed hashes from ancestor selector components.
    /// Used for O(1) bloom filter rejection before tree traversal.
    ancestor_hashes: AncestorHashes = AncestorHashes.init(),

    /// Precomputed backtracking analysis for optimized failure recovery.
    backtracking: BacktrackingInfo = BacktrackingInfo{},

    pub fn deinit(self: *ComplexSelector) void {
        self.compound.deinit();
        for (self.combinators) |*pair| {
            pair.compound.deinit();
        }
        self.allocator.free(self.combinators);
    }

    /// Calculate specificity of this complex selector
    /// SelectorList.hasOutsideSubject for this one selector.
    pub fn hasOutsideSubject(self: *const ComplexSelector, subject: bool) bool {
        if (SelectorList.compoundHasOutsideSubject(&self.compound, subject)) return true;
        for (self.combinators) |*pair| {
            if (SelectorList.compoundHasOutsideSubject(&pair.compound, false)) return true;
        }
        return false;
    }

    pub fn calculateSpecificity(self: *const ComplexSelector) Specificity {
        var spec = self.compound.calculateSpecificity();

        // Add specificity from all combinators
        for (self.combinators) |*pair| {
            spec = spec.add(pair.compound.calculateSpecificity());
        }

        return spec;
    }

    /// Compute ancestor hashes from the combinator chain.
    /// Call this after parsing to enable bloom filter fast-rejection.
    pub fn computeAncestorHashes(self: *ComplexSelector) void {
        self.ancestor_hashes = AncestorHashes.init();

        // Collect hashes from ancestor compounds (not the subject compound)
        for (self.combinators) |*pair| {
            self.collectHashesFromCompound(&pair.compound);
            if (self.ancestor_hashes.len >= 4) break; // Max 4 hashes
        }
    }

    /// Collect hashes from a compound selector's simple selectors.
    fn collectHashesFromCompound(self: *ComplexSelector, compound: *const CompoundSelector) void {
        for (compound.simple_selectors) |*simple| {
            switch (simple.*) {
                .Type => |type_sel| {
                    self.ancestor_hashes.addTagName(type_sel.tag_name);
                },
                .Id => |id_sel| {
                    self.ancestor_hashes.addId(id_sel.id);
                },
                .Class => |class_sel| {
                    self.ancestor_hashes.addClass(class_sel.class_name);
                },
                else => {},
            }
            if (self.ancestor_hashes.len >= 4) return;
        }
    }

    /// Compute backtracking information for optimized failure recovery.
    ///
    /// Analyzes the combinator chain to determine:
    /// - Which combinators allow descendant restart (space combinator)
    /// - Which combinators allow sibling restart (+ and ~ combinators)
    /// - Where restart should begin on failure
    ///
    /// This is similar to Firefox's computeBacktrackingInformation() in Stylo.
    pub fn computeBacktrackingInfo(self: *ComplexSelector) void {
        self.backtracking = BacktrackingInfo{};

        for (self.combinators, 0..) |*pair, i| {
            switch (pair.combinator) {
                .Descendant => {
                    self.backtracking.has_descendant_combinator = true;
                    if (self.backtracking.first_descendant_index == null) {
                        self.backtracking.first_descendant_index = i;
                    }
                },
                .NextSibling, .SubsequentSibling => {
                    self.backtracking.has_sibling_combinator = true;
                    if (self.backtracking.first_sibling_index == null) {
                        self.backtracking.first_sibling_index = i;
                    }
                },
                .Child => {
                    // Child combinator doesn't allow restart - must match exactly
                },
            }

            // Check for ID in ancestor compounds (for fast-rejection potential)
            for (pair.compound.simple_selectors) |*simple| {
                if (simple.* == .Id) {
                    self.backtracking.has_ancestor_id = true;
                    break;
                }
            }
        }
    }

    /// Determine what kind of retry is appropriate after a match failure.
    ///
    /// Returns the appropriate MatchResult hint based on where the failure occurred
    /// and what combinators are involved.
    pub fn getFailureRecovery(self: *const ComplexSelector, failed_at_index: usize) MatchResult {
        // If failure was at a descendant combinator, we can try other descendants
        if (failed_at_index < self.combinators.len) {
            const comb = self.combinators[failed_at_index].combinator;
            switch (comb) {
                .Descendant => return .not_matched_restart_descendant,
                .NextSibling, .SubsequentSibling => return .not_matched_restart_later_sibling,
                .Child => {
                    // Child combinator - check if there's a descendant combinator earlier
                    if (self.backtracking.first_descendant_index) |desc_idx| {
                        if (desc_idx < failed_at_index) {
                            return .not_matched_restart_descendant;
                        }
                    }
                    return .not_matched_globally;
                },
            }
        }

        // Failure at subject compound - check if we have restart options
        if (self.backtracking.has_descendant_combinator) {
            return .not_matched_restart_descendant;
        }
        if (self.backtracking.has_sibling_combinator) {
            return .not_matched_restart_later_sibling;
        }

        return .not_matched_globally;
    }
};

/// Combinator with associated compound selector
pub const CombinatorPair = struct {
    combinator: Combinator,
    compound: CompoundSelector,
};

/// Combinator types
pub const Combinator = enum {
    Descendant, // space (whitespace)
    Child, // >
    NextSibling, // +
    SubsequentSibling, // ~
};

/// Compound selector (multiple simple selectors for same element)
pub const CompoundSelector = struct {
    simple_selectors: []SimpleSelector,
    allocator: Allocator,
    /// Quirks Mode 4.1, "the :active and :hover quirk": a compound outside
    /// any functional pseudo-class's argument that uses :active or :hover
    /// and no type, attribute, ID or class selector, no other pseudo-class
    /// and no pseudo-element. In quirks mode it matches only elements that
    /// match :any-link. Decided here, so matching reads one flag.
    active_hover_quirk: bool = false,

    pub fn deinit(self: *CompoundSelector) void {
        for (self.simple_selectors) |*selector| {
            selector.deinit(self.allocator);
        }
        self.allocator.free(self.simple_selectors);
    }

    /// Calculate specificity of this compound selector
    pub fn calculateSpecificity(self: *const CompoundSelector) Specificity {
        var spec = Specificity{};

        for (self.simple_selectors) |*selector| {
            spec = spec.add(selector.calculateSpecificity());
        }

        return spec;
    }

    /// Whether the compound holds a pseudo-element (and so represents no
    /// element in the tree: querySelector and matches() never match it).
    pub fn hasPseudoElement(self: *const CompoundSelector) bool {
        for (self.simple_selectors) |*simple| if (simple.* == .PseudoElement) return true;
        return false;
    }
};

/// The namespace a type, universal or attribute selector accepts (Selectors
/// 4 5.3 and 6.4). With no prefix declared, a type selector without a prefix
/// accepts any namespace, and an attribute selector without one accepts only
/// no namespace.
pub const NamespaceConstraint = enum {
    /// `*|` - any namespace, or none.
    any,
    /// `|` - no namespace.
    none,
};

/// Simple selector (atomic selector)
pub const SimpleSelector = union(enum) {
    /// `*`, `*|*` (any namespace) or `|*` (no namespace).
    Universal: struct { namespace: NamespaceConstraint = .any },
    /// A type selector: its name as written and ASCII-lowercased (HTML
    /// 4.16.2 compares HTML elements in HTML documents with the lowercase).
    Type: struct { tag_name: []const u8, lower_name: []const u8, namespace: NamespaceConstraint = .any },
    Class: ClassSelector,
    Id: struct { id: []const u8 },
    Attribute: AttributeSelector,
    /// CSS Namespaces 3: only namespaced selectors use these extra arms.
    /// The URI belongs to the outer SelectorList's strings; the old
    /// any/none representations and their matcher paths stay unchanged.
    NamespaceURI: struct { uri: []const u8 },
    /// Box this rare arm so SimpleSelector's size does not increase for
    /// every ordinary selector merely to hold the additional URI.
    NamespacedAttribute: *const struct { uri: []const u8, attribute: AttributeSelector },
    /// CSSOM keeps this unresolved; nesting.zig resolves it before matching.
    Nesting,
    PseudoClass: PseudoClassSelector,
    PseudoElement: PseudoElementSelector,

    pub fn deinit(self: *SimpleSelector, allocator: Allocator) void {
        switch (self.*) {
            .NamespacedAttribute => |attribute| allocator.destroy(attribute),
            .PseudoClass => |*pseudo| pseudo.deinit(allocator),
            .PseudoElement => |*pseudo| pseudo.deinit(allocator),
            else => {},
        }
    }

    /// Calculate specificity contribution of this simple selector
    pub fn calculateSpecificity(self: *const SimpleSelector) Specificity {
        return switch (self.*) {
            .Universal, .NamespaceURI, .Nesting => Specificity{}, // 0,0,0
            .Type => Specificity{ .element = 1 }, // 0,0,1
            .Class => Specificity{ .class = 1 }, // 0,1,0
            .Id => Specificity{ .id = 1 }, // 1,0,0
            .Attribute, .NamespacedAttribute => Specificity{ .class = 1 }, // 0,1,0
            .PseudoClass => |*pseudo| pseudo.calculateSpecificity(), // varies
            // 0,0,1; ::slotted() adds its argument's (CSS Scoping 3.2.2).
            .PseudoElement => |*pseudo| pseudo.calculateSpecificity(),
        };
    }
};

/// A class selector (Selectors 4 6.6): its name, and the name as an id of
/// the Browser's attribute values, which the DOM's matcher fills on first
/// use (`operand`).
pub const ClassSelector = struct {
    class_name: []const u8,
    operand: ClassOperand = .{},
};

/// A class selector's name as an id of its document's Browser's attribute
/// values table (dom.attribute_values; lane nd2 batch 3), so a class check
/// compares ids, as Blink's compares AtomicStrings (CSSSelector's value,
/// lowercased in quirks mode by SetValue(value, match_lower_case)). Filled
/// and read only by the DOM's query matcher (dom.selector_matching), on the
/// thread of the document whose selector cache keeps the list; the style
/// engine's matching leaves it alone.
///
/// A WEAK cache - no reference is counted - unlike Blink's, whose selector
/// holds its AtomicString (a count on the StringImpl), so its name can never
/// be freed under it. A count here would make every cached compiled
/// selector a holder whose release has to run before its Browser's values
/// table ends - the document's selector cache and the CSSOM tearing down
/// against the Browser's tables, an order nothing fixes today. So the cell
/// keeps the id with the table's `operand_frees` when it was read: a record
/// an operand names is marked, and its free moves that count, so an id is
/// trusted only while no such record has been freed since (a freed record's
/// id can go to another value; tests/dom/nd2_class_tokens_test.zig pins
/// that the old id then matches nothing). The count is 64 bits, never reset
/// and never narrowed: a wrap could make a stale id look valid.
pub const ClassOperand = struct {
    /// The table the id is of (its address, compared only), null before
    /// the first match.
    table: ?*const anyopaque = null,
    /// The table's `operand_frees` when the id was read.
    frees: u64 = 0,
    /// The id, raw: the name's record, or its ASCII lowercase's when
    /// `folded`; 0 when the name is no token (it matches nothing).
    id: u32 = 0,
    /// The id is of the name ASCII-lowercased (a quirks-mode document).
    folded: bool = false,
    /// No id could be kept (a name too long to keep a record for): the
    /// matcher compares bytes.
    bytes: bool = false,
};

/// The attribute selector's case modifier (Selectors 4 6.3).
pub const AttributeCase = enum {
    /// No modifier: the document language decides (HTML 4.16.2).
    default,
    /// `i`: ASCII case-insensitive.
    insensitive,
    /// `s`: identical to.
    sensitive,
};

/// Attribute selector
pub const AttributeSelector = struct {
    /// The attribute's name as written, and ASCII-lowercased: HTML 4.16.2
    /// compares the lowercase with attributes of HTML elements in HTML
    /// documents and the name as written with every other attribute.
    name: []const u8,
    lower_name: []const u8,
    /// `[attr]` and `[|attr]` match only attributes in no namespace;
    /// `[*|attr]` any attribute with that local name.
    namespace: NamespaceConstraint = .none,
    matcher: AttributeMatcher,
    case: AttributeCase = .default,
    /// HTML 4.16.2: the lowercase name is one whose VALUES an HTML element
    /// in an HTML document matches ASCII case-insensitively (without `s`).
    /// Decided once, here, so matching plain selectors never looks it up.
    html_case_insensitive_value: bool = false,
};

/// Attribute matching operators
pub const AttributeMatcher = union(enum) {
    Presence, // [attr]
    Exact: struct { value: []const u8 }, // [attr="value"]
    Prefix: struct { value: []const u8 }, // [attr^="value"]
    Suffix: struct { value: []const u8 }, // [attr$="value"]
    Substring: struct { value: []const u8 }, // [attr*="value"]
    Includes: struct { value: []const u8 }, // [attr~="value"]
    DashMatch: struct { value: []const u8 }, // [attr|="value"]
};

/// Pseudo-class selector
pub const PseudoClassSelector = struct {
    kind: PseudoClassKind,

    pub fn deinit(self: *PseudoClassSelector, allocator: Allocator) void {
        switch (self.kind) {
            .Not, .Is, .Where, .Has => |selector_list_ptr| {
                selector_list_ptr.releaseBoxed();
            },
            .Host => |maybe| if (maybe) |selector_list_ptr| {
                selector_list_ptr.releaseBoxed();
            },
            .NthChild, .NthLastChild => |pattern| if (pattern.of) |selector_list_ptr| {
                selector_list_ptr.releaseBoxed();
            },
            .Lang => |ranges| allocator.free(ranges),
            else => {},
        }
    }

    /// Calculate specificity contribution of this pseudo-class
    pub fn calculateSpecificity(self: *const PseudoClassSelector) Specificity {
        return switch (self.kind) {
            // :where() always has 0 specificity
            .Where => Specificity{},

            // :is(), :not(), :has() take the max specificity of their arguments
            .Is, .Not, .Has => |selector_list_ptr| maxSpecificity(selector_list_ptr),

            // Selectors 4 16.1: ":nth-child(An+B of S)" is the specificity of
            // a pseudo-class plus that of its most specific complex selector
            // in S.
            .NthChild, .NthLastChild => |pattern| blk: {
                var spec = Specificity{ .class = 1 };
                if (pattern.of) |selector_list_ptr| spec = spec.add(maxSpecificity(selector_list_ptr));
                break :blk spec;
            },

            // CSS Scoping: :host() is a pseudo-class plus its argument.
            .Host => |maybe| blk: {
                var spec = Specificity{ .class = 1 };
                if (maybe) |selector_list_ptr| spec = spec.add(maxSpecificity(selector_list_ptr));
                break :blk spec;
            },

            // All other pseudo-classes count as class selectors (0,1,0)
            else => Specificity{ .class = 1 },
        };
    }

    fn maxSpecificity(list: *const SelectorList) Specificity {
        var max_spec = Specificity{};
        for (list.selectors) |*selector| max_spec = max_spec.max(selector.calculateSpecificity());
        return max_spec;
    }
};

/// Direction for :dir() pseudo-class
pub const Direction = enum {
    ltr,
    rtl,
    /// Selectors 4 7.1: "Values other than ltr and rtl are not invalid, but
    /// do not match anything."
    other,
};

/// Pseudo-class types
pub const PseudoClassKind = union(enum) {
    // Structural pseudo-classes
    FirstChild,
    LastChild,
    OnlyChild,
    /// :only-child after a named view transition pseudo-element, which tests
    /// that pseudo-element in its pseudo-element tree (View Transitions 1
    /// §3.1: ":only-child matches" a descendant of the pseudo-element root
    /// with no siblings), not its originating element.
    PseudoElementOnlyChild,
    FirstOfType,
    LastOfType,
    OnlyOfType,
    Empty,
    Root,

    // Nth pseudo-classes
    NthChild: NthPattern,
    NthLastChild: NthPattern,
    NthOfType: NthPattern,
    NthLastOfType: NthPattern,

    // Link pseudo-classes
    AnyLink,
    Link,
    Visited,

    // User action pseudo-classes
    Hover,
    Active,
    Focus,
    FocusVisible,
    FocusWithin,

    // Input pseudo-classes
    Enabled,
    Disabled,
    ReadOnly,
    ReadWrite,
    Checked,
    Valid,
    Invalid,
    Default,
    Indeterminate,
    Required,
    Optional,
    InRange,
    OutOfRange,
    PlaceholderShown,
    Autofill,
    UserValid,
    UserInvalid,
    Open,
    PopoverOpen,
    Modal,
    /// Fullscreen 5.1 :fullscreen.
    Fullscreen,
    /// A UA style sheet's `:-internal-list-box`: a select element rendered
    /// as a list box (HTML 15.5.16; Blink's :-internal-list-box, WebKit's
    /// :not(:-internal-uses-menulist)). Never parsed in author style.
    InternalListBox,
    Playing,
    Paused,
    Seeking,
    Buffering,
    Stalled,
    Muted,
    VolumeLocked,
    /// The heading levels :heading() matches, bit n-1 for level n (1-9).
    Heading: u9,

    // Language pseudo-classes: :lang()'s language ranges (Selectors 4 7.2),
    // the slice owned by the pseudo-class, the strings by the list.
    Lang: []const []const u8,
    Dir: Direction,

    // Negation and matching
    Not: *SelectorList,
    Is: *SelectorList,
    Where: *SelectorList,
    /// :has(<relative-selector-list>): every selector is relative.
    Has: *SelectorList,

    // Scoping
    Scope,

    /// CSS Scoping 3.2.1: `:host` (null) or `:host(<compound-selector>)` - the
    /// shadow host, seen from inside its shadow tree. (:host-context() is
    /// not supported: see functionalPseudoClass.)
    Host: ?*SelectorList,

    // Location pseudo-class (Selectors 4 8.2): the document's target element.
    Target,

    // Custom state (HTML "custom state pseudo-class"): :state(<ident>)
    State: []const u8,

    // HTML 4.16.3: an element whose custom-element state is defined.
    Defined,
};

/// Nth pattern (an+b)
pub const NthPattern = struct {
    a: i32, // Coefficient
    b: i32, // Constant
    /// ":nth-child(An+B of S)" and ":nth-last-child(An+B of S)": only the
    /// siblings matching S count, and the element must match S itself
    /// (Selectors 4 13.3.1). OWNED by the pseudo-class; null without "of".
    of: ?*SelectorList = null,
};

/// Pseudo-element selector: its name, ASCII-lowercased (Selectors 4 3.6.1).
/// A pseudo-element is no element of the tree, so a compound holding one
/// matches no element - except for the style engine, which matches
/// ::slotted() against the elements assigned to a slot and ::part() against
/// the parts of a shadow host (CSS Scoping 3.2.2, CSS Shadow Parts 4.1).
pub const PseudoElementSelector = struct {
    name: []const u8,
    /// ::slotted(<compound-selector>): the argument, a one-selector list.
    /// OWNED by the pseudo-element; null for any other.
    argument: ?*SelectorList = null,
    /// ::part(<ident>+): the part names, which an element must all have.
    /// The array is OWNED; each name, like every name in the AST, is a slice
    /// of the parsed text or of the outer list's decoded strings.
    part_names: []const []const u8 = &.{},
    /// The name a named pseudo-element selects: a named view transition
    /// pseudo-element's <pt-name-selector> <custom-ident> (View Transitions
    /// 1 §5.2.1; null for `*`, which matches every name) or ::highlight()'s
    /// <custom-ident> (CSS Highlight API 1 §4.1). Decoded, case-sensitive.
    name_argument: ?[]const u8 = null,
    /// A named view transition pseudo-element's <pt-class-selector> (View
    /// Transitions 2 §10.4): classes the captured element's class list must
    /// all contain. The array is OWNED, its names like part_names'.
    class_arguments: []const []const u8 = &.{},

    pub fn deinit(self: *PseudoElementSelector, allocator: Allocator) void {
        if (self.argument) |list| {
            list.releaseBoxed();
            self.argument = null;
        }
        if (self.part_names.len != 0) allocator.free(self.part_names);
        self.part_names = &.{};
        if (self.class_arguments.len != 0) allocator.free(self.class_arguments);
        self.class_arguments = &.{};
    }

    /// One of the named view transition pseudo-elements (View Transitions 1
    /// §5.2.1): ::view-transition-group(), -image-pair(), -old() and -new().
    pub fn isNamedViewTransition(self: *const PseudoElementSelector) bool {
        return isNamedViewTransitionName(self.name);
    }

    pub fn calculateSpecificity(self: *const PseudoElementSelector) Specificity {
        // View Transitions 2 §10.4: a named view transition pseudo-element
        // with a <custom-ident> name or at least one class has a type
        // selector's specificity; with `*` and no class, zero.
        if (self.isNamedViewTransition() and self.name_argument == null and self.class_arguments.len == 0) return .{};
        const own = Specificity{ .element = 1 };
        const list = self.argument orelse return own;
        if (list.selectors.len == 0) return own;
        return own.add(list.selectors[0].calculateSpecificity());
    }
};

/// One of the named view transition pseudo-elements' names (View
/// Transitions 1 §5.2.1), as the parser keeps them (lowercase).
pub fn isNamedViewTransitionName(name: []const u8) bool {
    for ([_][]const u8{ "view-transition-group", "view-transition-image-pair", "view-transition-old", "view-transition-new" }) |named| {
        if (std.mem.eql(u8, name, named)) return true;
    }
    return false;
}

// ============================================================================
// Parser Errors
// ============================================================================

pub const ParserError = error{
    UnexpectedToken,
    UnexpectedEOF,
    InvalidSelector,
    OutOfMemory,
};

/// Selectors 4 17.1 "parse a selector": `source` as a <selector-list>, or an
/// error when it is an invalid selector. The list owns what it decoded.
pub fn parseSelectorList(allocator: Allocator, source: []const u8) ParserError!SelectorList {
    return parseWithOptions(allocator, source, .{});
}

/// A stylesheet's namespace bindings, borrowed ONLY for the parse. Each
/// URI used by the AST is copied into the outer list's owned strings.
pub const NamespaceResolver = struct {
    context: ?*const anyopaque = null,
    resolve: *const fn (?*const anyopaque, []const u8) ?[]const u8,
    default: ?[]const u8 = null,
};

pub const NestingContext = enum { style, scope };

/// The most blocks a selector opens one inside another: Firefox 159's
/// bound, cssparser's REASONABLE_NESTED_BLOCK_LIMIT (servo/rust-cssparser
/// src/parser.rs `parse_nested_block`: entering a block when 75 are open is
/// TooManyNestedBlocks). Selectors 4 sets no limit, and Chrome and Safari
/// parse 10,000 nested :is() but crash at 60,000 (Safari at 10,000); the
/// user's ruling (2026-11-08): Firefox's bound over the spec's unlimited
/// depth, because a deep-nesting crash takes down Crane's whole process -
/// and the bound keeps every walker of the selector tree (deinit,
/// specificity, the matchers, nesting resolution) within 75 levels.
/// css/rules.zig keeps the same bound for nested rules, and drops a style
/// rule whose selector would pass it beside its enclosing rule blocks.
pub const max_nested_blocks = 75;

pub const ParseOptions = struct {
    namespaces: ?NamespaceResolver = null,
    /// Nearest style/scope ancestor, ignoring intervening group rules.
    nesting: ?NestingContext = null,
    /// A UA style sheet's selector: it may use the UA-only pseudo-classes
    /// (:-internal-list-box), as Blink's CSSSelectorParser allows its
    /// -internal- pseudo-classes only in UA sheet mode.
    user_agent: bool = false,
};

pub fn parseWithOptions(allocator: Allocator, source: []const u8, options: ParseOptions) ParserError!SelectorList {
    return parseWithMode(allocator, source, options, false);
}

/// CSS Conditional 4 section 2.1: selector() accepts ONE complex selector,
/// with no forgiving parsing, even inside :is() and :where().
pub fn isSupported(allocator: Allocator, source: []const u8, options: ParseOptions) error{OutOfMemory}!bool {
    var list = parseWithMode(allocator, source, options, true) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return false,
    };
    defer list.deinit();
    return list.selectors.len == 1;
}

fn parseWithMode(allocator: Allocator, source: []const u8, options: ParseOptions, comptime support_check: bool) ParserError!SelectorList {
    // The tokens and the parse's working lists live on the stack while they
    // fit: querySelector parses on every call, and allocations are most of a
    // short selector's cost. The list and its strings use `allocator`.
    var stack_buffer: [4096]u8 = undefined;
    var stack: std.heap.BufferFirstAllocator = .init(&stack_buffer, allocator);
    const scratch = stack.allocator();
    var tokenizer = Tokenizer.init(scratch, source);
    var parser = try Parser.initWithScratch(allocator, scratch, &tokenizer);
    defer parser.deinit();
    parser.namespaces = options.namespaces;
    parser.nesting = options.nesting;
    parser.user_agent = options.user_agent;
    parser.support_check = support_check;
    // selector() is a function block of its own: the selector inside it
    // starts one block deep (Firefox 159: CSS.supports("selector(" + 74
    // nested :is() + ...) is true, 75 false).
    if (support_check) parser.block_depth = 1;
    return parser.parse();
}

/// A CSSOM selector and its owned serialized text. The caller frees text
/// and deinits selectors; their lifetimes remain paired.
pub const CssomSelector = struct { text: []u8, selectors: SelectorList };

/// Consumes `source` on success AND failure. Component-value preprocessing
/// has already run. Only parsed An+B spans change here; a forgiven invalid
/// selector remains unparsed text, never accidentally repaired.
pub fn parseCssomOwned(allocator: Allocator, source: []u8, options: ParseOptions) ParserError!CssomSelector {
    errdefer allocator.free(source);
    var stack_buffer: [4096]u8 = undefined;
    var stack: std.heap.BufferFirstAllocator = .init(&stack_buffer, allocator);
    const scratch = stack.allocator();
    var tokenizer = Tokenizer.init(scratch, source);
    var parser = try Parser.initWithScratch(allocator, scratch, &tokenizer);
    defer parser.deinit();
    var rewrites: std.ArrayList(AnBRewrite) = .empty;
    defer rewrites.deinit(scratch);
    parser.namespaces = options.namespaces;
    parser.nesting = options.nesting;
    parser.user_agent = options.user_agent;
    parser.anb_rewrites = &rewrites;
    parser.preserve_nesting = true;
    var list = try parser.parse();
    errdefer list.deinit();
    if (rewrites.items.len == 0) return .{ .text = source, .selectors = list };
    // Recursive pseudo-classes can add inner spans before their outer An+B.
    std.mem.sort(AnBRewrite, rewrites.items, {}, struct {
        fn less(_: void, a: AnBRewrite, b: AnBRewrite) bool {
            // An insertion (start == end) goes before a replacement that
            // starts where it is.
            return a.start < b.start or (a.start == b.start and a.end < b.end);
        }
    }.less);
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(allocator);
    var cursor: usize = 0;
    var previous: ?AnBRewrite = null;
    for (rewrites.items) |rewrite| {
        // compoundArgument validates once, then parses its one-selector
        // list. Its duplicate successful spans are identical.
        if (rewrite.start < cursor) continue;
        if (previous) |p| if (p.start == rewrite.start and p.end == rewrite.end) continue;
        previous = rewrite;
        try out.appendSlice(allocator, source[cursor..rewrite.start]);
        var buffer: [64]u8 = undefined;
        try out.appendSlice(allocator, rewrite.text(&buffer));
        cursor = rewrite.end;
    }
    try out.appendSlice(allocator, source[cursor..]);
    const text = try out.toOwnedSlice(allocator);
    errdefer allocator.free(text);
    // Names without escapes still point into source, not the shorter text.
    // Use the existing owned-string list, never dangling borrowed slices.
    const count = list.strings.len;
    list.strings = try allocator.realloc(list.strings, count + 1);
    list.strings[count] = source;
    return .{ .text = text, .selectors = list };
}

/// A span of the source CSSOM's serialization replaces: an An+B (CSS Syntax 3
/// 9.1), the implicit `& ` of a nested style rule, or `literal` - what CSSOM
/// 5.2 "serialize a selector" writes for that part (lane maj1: combinators,
/// list separators, attribute selectors, namespace prefixes, legacy
/// pseudo-elements). Literal texts live in the parse's scratch memory.
/// CSSOM "serialize a string": in double quotes, U+0000 as U+FFFD, a
/// control character as an escape followed by a space, '"' and '\'
/// escaped.
fn appendCssString(allocator: Allocator, out: *std.ArrayList(u8), value: []const u8) Allocator.Error!void {
    try out.append(allocator, '"');
    for (value) |c| switch (c) {
        0 => try out.appendSlice(allocator, "\u{FFFD}"),
        0x01...0x1F, 0x7F => try out.print(allocator, "\\{x} ", .{c}),
        '"', '\\' => {
            try out.append(allocator, '\\');
            try out.append(allocator, c);
        },
        else => try out.append(allocator, c),
    };
    try out.append(allocator, '"');
}

const AnBRewrite = struct {
    start: usize,
    end: usize,
    a: i32 = 0,
    b: i32 = 0,
    has_of: bool = false,
    prefix: bool = false,
    literal: ?[]const u8 = null,

    /// CSS Syntax 3 section 9.1, steps 1–5.
    fn text(self: AnBRewrite, buffer: *[64]u8) []const u8 {
        if (self.literal) |literal| return literal;
        if (self.prefix) return "& ";
        var written: usize = 0;
        if (self.a == 0) {
            written = (std.fmt.bufPrint(buffer, "{d}", .{self.b}) catch |err| invariant.unexpected(err, @src())).len;
        } else {
            const first = if (self.a == 1) "n" else if (self.a == -1) "-n" else std.fmt.bufPrint(buffer, "{d}n", .{self.a}) catch |err| invariant.unexpected(err, @src());
            if (self.a == 1 or self.a == -1) @memcpy(buffer[0..first.len], first);
            written = first.len;
            if (self.b != 0) written += (std.fmt.bufPrint(buffer[written..], "{s}{d}", .{ if (self.b > 0) "+" else "", self.b }) catch |err| invariant.unexpected(err, @src())).len;
        }
        if (self.has_of) {
            buffer[written] = ' ';
            written += 1;
        }
        return buffer[0..written];
    }
};

// ============================================================================
// Parser
// ============================================================================

/// What a selector may contain where it is being parsed.
const Context = struct {
    /// Only <complex-real-selector>s: no pseudo-element (the arguments of
    /// :is(), :where(), :not(), :has(), :nth-child(of) and :host()).
    real: bool = false,
    /// Inside :has(), where :has() is not valid (Selectors 4 4.5).
    in_has: bool = false,
    /// Selectors 4 sections 4.2–4.4: no implicit default namespace on
    /// the SUBJECT of a logical combination's argument. Explicit type
    /// and universal selectors, and ancestor compounds, still receive it.
    resist_default_namespace: bool = false,
    /// The argument of a logical combination that follows a pseudo-element
    /// (its name): it may hold only the pseudo-classes that may follow that
    /// pseudo-element (Selectors 4 3.6.3), and after a named view
    /// transition pseudo-element its :only-child tests that pseudo-element
    /// (PseudoElementOnlyChild).
    after_pseudo_element: ?[]const u8 = null,
    /// Inside a compound-selector argument (:host(), :host-context(),
    /// ::slotted()): a logical combination there takes compound selectors
    /// only, no combinator - Chrome and Firefox reject `:host(:not(.a .b))`
    /// (css/selectors/parsing/parse-not.html).
    compound_only: bool = false,
};

/// An end-of-input token, what reading past a range returns.
const eof_token = Token{ .tag = .eof, .value = "", .start = 0, .end = 0 };

/// A cursor over a range of tokens: a block's contents or a comma-separated
/// piece. Past its end it reads EOF.
const Stream = struct {
    tokens: []const Token,
    pos: usize = 0,

    fn peek(self: *const Stream) Token {
        return self.peekAt(0);
    }

    fn peekAt(self: *const Stream, offset: usize) Token {
        const at = self.pos + offset;
        return if (at < self.tokens.len) self.tokens[at] else eof_token;
    }

    fn atEnd(self: *const Stream) bool {
        return self.pos >= self.tokens.len;
    }

    fn advance(self: *Stream) void {
        self.pos += 1;
    }

    /// Skip whitespace; whether there was any.
    fn skipWhitespace(self: *Stream) bool {
        const before = self.pos;
        while (self.pos < self.tokens.len and self.tokens[self.pos].tag == .whitespace) self.pos += 1;
        return self.pos != before;
    }
};

pub const Parser = struct {
    /// What the SelectorList and its strings are allocated with.
    allocator: Allocator,
    /// The tokens and the working lists of the parse, freed before it
    /// returns (the tokenizer's allocator).
    scratch: Allocator,
    tokenizer: *Tokenizer,
    /// Every token of the input, the EOF token last.
    tokens: []Token,
    /// Decoded and lowercased strings, handed to the list `parse` returns.
    strings: std.ArrayList([]u8) = .empty,
    /// After `parse`: the token the parse stopped at - always the EOF token,
    /// since the whole input is the selector list.
    current_token: ?Token = null,
    namespaces: ?NamespaceResolver = null,
    support_check: bool = false,
    nesting: ?NestingContext = null,
    preserve_nesting: bool = false,
    /// ParseOptions.user_agent.
    user_agent: bool = false,
    /// Present only for CSSOM: successful An+B spans, never a failed branch.
    anb_rewrites: ?*std.ArrayList(AnBRewrite) = null,
    /// The blocks open where the parse is: function blocks of functional
    /// pseudo-classes and pseudo-elements (`max_nested_blocks`).
    block_depth: usize = 0,
    /// A function block past `max_nested_blocks` was met: the selector is
    /// invalid whole, and no forgiving list recovers it.
    too_deep: bool = false,

    pub fn init(allocator: Allocator, tokenizer: *Tokenizer) ParserError!Parser {
        return initWithScratch(allocator, tokenizer.allocator, tokenizer);
    }

    /// `scratch` is the tokenizer's allocator, for the tokens and the
    /// parse's working lists; `allocator` makes what `parse` returns.
    pub fn initWithScratch(allocator: Allocator, scratch: Allocator, tokenizer: *Tokenizer) ParserError!Parser {
        const tokens = try tokenizer.tokenize();
        var parser = Parser{ .allocator = allocator, .scratch = scratch, .tokenizer = tokenizer, .tokens = tokens };
        errdefer parser.deinit();
        // Decode, once, every value written with an escape (or a NUL or a
        // surrogate): the AST holds the decoded values.
        for (parser.tokens) |*token| {
            if (!token.needs_decode) continue;
            const decoded = try tokenizer_mod.decode(allocator, token.*);
            parser.strings.append(allocator, decoded) catch |err| {
                allocator.free(decoded);
                return err;
            };
            token.value = decoded;
        }
        parser.current_token = tokens[0];
        return parser;
    }

    pub fn deinit(self: *Parser) void {
        self.scratch.free(self.tokens);
        for (self.strings.items) |s| self.allocator.free(s);
        self.strings.deinit(self.allocator);
    }

    /// Selectors 4 17.1 "parse a selector": the whole input as a
    /// <selector-list>. The list owns the strings the parse decoded.
    pub fn parse(self: *Parser) ParserError!SelectorList {
        const all = self.tokens[0 .. self.tokens.len - 1];
        var list = try self.parseList(all, .{}, .{ .forgiving = false, .relative = self.nesting != null, .nesting = self.nesting });
        errdefer list.deinit();
        self.current_token = self.tokens[self.tokens.len - 1];
        list.strings = try self.strings.toOwnedSlice(self.allocator);
        for (list.selectors) |*complex| complex.has_outside_subject = complex.hasOutsideSubject(true);
        return list;
    }

    // ========================================================================
    // Lists
    // ========================================================================

    const ListKind = struct {
        /// <forgiving-selector-list> (16.1): invalid items are dropped.
        forgiving: bool,
        /// <relative-selector-list>.
        relative: bool,
        nesting: ?NestingContext = null,
    };

    /// A comma-separated list of complex (or relative) selectors over
    /// `tokens`. CSS Syntax 3 5.4.2 "parse a comma-separated list according
    /// to a CSS grammar": commas inside blocks do not separate.
    fn parseList(self: *Parser, tokens: []const Token, ctx: Context, kind: ListKind) ParserError!SelectorList {
        var selectors: std.ArrayList(ComplexSelector) = .empty;
        defer selectors.deinit(self.scratch);
        errdefer for (selectors.items) |*selector| selector.deinit();

        var piece_start: usize = 0;
        var i: usize = 0;
        while (true) {
            const at_comma = i < tokens.len and tokens[i].tag == .comma;
            if (i >= tokens.len or at_comma) {
                const piece = tokens[piece_start..i];
                const rewrite_count = if (self.anb_rewrites) |rewrites| rewrites.items.len else 0;
                if (self.parseComplex(piece, ctx, kind.relative, kind.nesting)) |selector| {
                    selectors.append(self.scratch, selector) catch |err| {
                        var dropped = selector;
                        dropped.deinit();
                        return err;
                    };
                } else |err| switch (err) {
                    error.OutOfMemory => return err,
                    // 16.1 "Remove all failure items ... and all items that
                    // are invalid selectors."
                    else => {
                        if (self.anb_rewrites) |rewrites| rewrites.shrinkRetainingCapacity(rewrite_count);
                        // A block past `max_nested_blocks` is not forgiven:
                        // Firefox never enters it, and the ")" it leaves
                        // unmatched ends the enclosing blocks early, so the
                        // whole selector is invalid.
                        if (!kind.forgiving or self.support_check or self.too_deep) return err;
                    },
                }
                // CSSOM 5.2 "serialize a group of selectors": "serialize a
                // comma-separated list" - each item without the whitespace
                // around it, then ", " (a forgiven item keeps its text).
                try self.trimSpan(piece);
                if (at_comma) try self.serializeAs(tokens[i].start, tokens[i].end, ", ");
                if (i >= tokens.len) break;
                i += 1;
                piece_start = i;
                continue;
            }
            i = try self.skipComponentValue(tokens, i);
        }

        return SelectorList{
            .selectors = try self.allocator.dupe(ComplexSelector, selectors.items),
            .allocator = self.allocator,
        };
    }

    /// The index after the component value at `start`: a token, or a whole
    /// block or function up to its closing token (or the end).
    fn skipComponentValue(self: *Parser, tokens: []const Token, start: usize) ParserError!usize {
        if (closerOf(tokens[start].tag) == null) return start + 1;
        const close = try self.matchingClose(tokens, start);
        return if (close < tokens.len) close + 1 else close;
    }

    /// The index of the token closing the block or function opened at
    /// `open`, or `tokens.len` when the end of the input closes it (CSS
    /// Syntax 3 5.5.9 / 5.5.10: a parse error, not a failure). A closing
    /// token of another kind inside is an ordinary token.
    fn matchingClose(self: *Parser, tokens: []const Token, open: usize) ParserError!usize {
        var expected: std.ArrayList(Token.Tag) = .empty;
        defer expected.deinit(self.scratch);
        try expected.append(self.scratch, closerOf(tokens[open].tag).?);
        var i = open + 1;
        while (i < tokens.len) : (i += 1) {
            const tag = tokens[i].tag;
            if (tag == expected.items[expected.items.len - 1]) {
                _ = expected.pop();
                if (expected.items.len == 0) return i;
            } else if (closerOf(tag)) |closer| {
                try expected.append(self.scratch, closer);
            }
        }
        return tokens.len;
    }

    fn closerOf(tag: Token.Tag) ?Token.Tag {
        return switch (tag) {
            .function, .lparen => .rparen,
            .lbracket => .rbracket,
            .lbrace => .rbrace,
            else => null,
        };
    }

    // ========================================================================
    // Complex selectors
    // ========================================================================

    /// <complex-selector> (or <relative-selector>) over all of `tokens`,
    /// whitespace around it allowed. Stored right to left.
    fn parseComplex(self: *Parser, tokens: []const Token, ctx: Context, relative: bool, nesting: ?NestingContext) ParserError!ComplexSelector {
        var stream = Stream{ .tokens = tokens };
        _ = stream.skipWhitespace();

        const first_token = stream.peek();
        const explicit_combinator = combinatorOf(first_token) != null;
        var contains_nesting = false;
        if (nesting != null) for (tokens) |token| {
            // Nesting 1 section 3.1 counts a delim '&' even inside a
            // forgiven unknown pseudo-class, but never inside a string.
            if (token.isDelim('&')) {
                contains_nesting = true;
                break;
            }
        };

        var ltr_compounds: std.ArrayList(CompoundSelector) = .empty;
        defer ltr_compounds.deinit(self.scratch);
        var ltr_combinators: std.ArrayList(Combinator) = .empty;
        defer ltr_combinators.deinit(self.scratch);
        errdefer for (ltr_compounds.items) |*compound| compound.deinit();

        // <relative-selector> = <combinator>? <complex-selector>: with no
        // combinator the descendant combinator is implied (3.4).
        var initial_combinator: ?Combinator = null;
        if (relative) {
            initial_combinator = combinatorOf(stream.peek()) orelse .Descendant;
            if (combinatorOf(stream.peek())) |explicit| {
                const written = stream.peek();
                stream.advance();
                _ = stream.skipWhitespace();
                // CSSOM 5.2: the combinator, then one space.
                if (!stream.atEnd()) try self.serializeAs(written.start, stream.peek().start, switch (explicit) {
                    .Child => "> ",
                    .NextSibling => "+ ",
                    .SubsequentSibling => "~ ",
                    else => " ",
                });
            }
        }

        // "An empty selector, i.e. one that contains no compound selector,
        // is invalid."
        if (stream.atEnd()) return error.InvalidSelector;

        while (true) {
            var compound = try self.parseCompound(&stream, ctx);
            const has_pseudo_element = compound.hasPseudoElement();
            ltr_compounds.append(self.scratch, compound) catch |err| {
                compound.deinit();
                return err;
            };

            const left_end = stream.tokens[stream.pos - 1].end;
            const had_whitespace = stream.skipWhitespace();
            if (stream.atEnd()) break;
            // 3.6.5: a combinator after a pseudo-element is invalid (none of
            // the pseudo-elements here has internal structure).
            if (has_pseudo_element) return error.InvalidSelector;
            // A compound-selector argument's logical combinations hold
            // compounds only.
            if (ctx.compound_only) return error.InvalidSelector;

            const combinator: Combinator = if (combinatorOf(stream.peek())) |explicit| blk: {
                stream.advance();
                _ = stream.skipWhitespace();
                break :blk explicit;
            } else if (had_whitespace) .Descendant else return error.InvalidSelector;
            // A combinator with no compound after it.
            if (stream.atEnd()) return error.InvalidSelector;
            // CSSOM 5.2 step 3: a single space, the combinator and another
            // space - one space for the descendant combinator.
            try self.serializeAs(left_end, stream.peek().start, combinatorText(combinator));
            try ltr_combinators.append(self.scratch, combinator);
        }

        // Convert to RTL storage order: [div, p, span] with combinators
        // [>, +] becomes compound=span, combinators=[{+, p}, {>, div}].
        const compounds = ltr_compounds.items;
        const pairs: []CombinatorPair = if (compounds.len == 1) &.{} else try self.allocator.alloc(CombinatorPair, compounds.len - 1);
        for (pairs, 0..) |*pair, k| {
            const i = compounds.len - 2 - k;
            pair.* = .{ .combinator = ltr_combinators.items[i], .compound = compounds[i] };
        }
        const subject = compounds[compounds.len - 1];
        // Ownership of every compound has moved into `result`.
        ltr_compounds.clearRetainingCapacity();

        var result = ComplexSelector{
            .compound = subject,
            .combinators = pairs,
            .allocator = self.allocator,
            .is_relative = relative,
            .initial_combinator = initial_combinator,
        };
        errdefer result.deinit();
        if (nesting) |context_kind| {
            const has_scope = context_kind == .scope and @import("nesting.zig").containsScope(&result);
            if (explicit_combinator or (!contains_nesting and !has_scope)) {
                const simples = try self.allocator.alloc(SimpleSelector, 1);
                var owns_simples = true;
                errdefer if (owns_simples) self.allocator.free(simples);
                // Cascade 6 3.5.3: a scoped style rule's selector is relative,
                // "with the scoping root and descendant combinator implied at
                // the start" - implied, so it adds no specificity
                // (scope-specificity.html: `@scope (#main) { .b }` is
                // (0,1,0) in all three browsers): :where(:scope), the anchor
                // Blink also builds (CSSSelectorParser's implicit scope).
                simples[0] = if (context_kind == .style) .Nesting else try @import("nesting.zig").scopeReference(self.allocator);
                errdefer if (owns_simples) simples[0].deinit(self.allocator);
                const old_len = result.combinators.len;
                result.combinators = try self.allocator.realloc(result.combinators, old_len + 1);
                result.combinators[old_len] = .{
                    .combinator = initial_combinator orelse .Descendant,
                    .compound = .{ .allocator = self.allocator, .simple_selectors = simples },
                };
                owns_simples = false;
                // Scope's implicit anchor is omitted by CSSOM. A style
                // rule's implicit & is serialized (Nesting 1 section 3.1).
                if (context_kind == .style) if (self.anb_rewrites) |rewrites|
                    try rewrites.append(self.scratch, .{ .start = first_token.start, .end = first_token.start, .prefix = true });
            }
            result.is_relative = false;
            result.initial_combinator = null;
        }
        result.computeAncestorHashes();
        result.computeBacktrackingInfo();
        return result;
    }

    /// <combinator> = '>' | '+' | '~'
    fn combinatorOf(token: Token) ?Combinator {
        if (token.tag != .delim) return null;
        return switch (token.delim) {
            '>' => .Child,
            '+' => .NextSibling,
            '~' => .SubsequentSibling,
            else => null,
        };
    }

    // ========================================================================
    // Compound selectors
    // ========================================================================

    /// <compound-selector> [ <pseudo-compound-selector> ]*: a type selector
    /// and subclass selectors, then pseudo-elements with the pseudo-classes
    /// allowed after them - no whitespace in between.
    fn parseCompound(self: *Parser, stream: *Stream, ctx: Context) ParserError!CompoundSelector {
        var simples: std.ArrayList(SimpleSelector) = .empty;
        defer simples.deinit(self.scratch);
        errdefer for (simples.items) |*simple| simple.deinit(self.allocator);

        const type_selector = try self.parseTypeSelector(stream);
        // Selectors 4 3.6.3: after a pseudo-element only pseudo-classes may
        // follow - in a logical combination's argument too (`after`).
        const after_element = ctx.after_pseudo_element;
        if (type_selector != null and after_element != null) {
            var dropped = type_selector.?.simple;
            dropped.deinit(self.allocator);
            return error.InvalidSelector;
        }
        if (type_selector) |resolved| {
            try simples.append(self.scratch, resolved.simple);
            if (resolved.uri) |uri| try simples.append(self.scratch, .{ .NamespaceURI = .{ .uri = uri } });
        }

        // The pseudo-element the compound has reached, if any.
        var pseudo_element: ?[]const u8 = null;
        while (true) {
            const token = stream.peek();
            var simple: SimpleSelector = switch (token.tag) {
                .hash => blk: {
                    // <id-selector> = <hash-token>, whose value "must be an
                    // identifier".
                    if (!token.hash_is_id or pseudo_element != null or after_element != null) return error.InvalidSelector;
                    stream.advance();
                    break :blk .{ .Id = .{ .id = token.value } };
                },
                .delim => blk: {
                    if (token.delim == '&') {
                        if (pseudo_element != null or after_element != null) return error.InvalidSelector;
                        stream.advance();
                        break :blk if (self.preserve_nesting) .Nesting else try @import("nesting.zig").scopeReference(self.allocator);
                    }
                    // <class-selector> = '.' <ident-token>
                    if (token.delim != '.') break;
                    if (pseudo_element != null or after_element != null) return error.InvalidSelector;
                    const name = stream.peekAt(1);
                    if (name.tag != .ident) return error.InvalidSelector;
                    stream.pos += 2;
                    break :blk .{ .Class = .{ .class_name = name.value } };
                },
                .lbracket => blk: {
                    if (pseudo_element != null or after_element != null) return error.InvalidSelector;
                    // An attribute selector is a [] block: past
                    // `max_nested_blocks` it is an invalid item (Firefox
                    // 159: ':is(' x 75 + '[id]' parses, matching nothing -
                    // the unentered block's "]" leaves the ")"s paired).
                    if (self.block_depth >= max_nested_blocks) return error.InvalidSelector;
                    const open = stream.pos;
                    const close = try self.matchingClose(stream.tokens, stream.pos);
                    const contents = stream.tokens[stream.pos + 1 .. close];
                    stream.pos = if (close < stream.tokens.len) close + 1 else close;
                    var parsed = try self.parseAttribute(contents);
                    errdefer parsed.deinit(self.allocator);
                    if (self.anb_rewrites != null and close < stream.tokens.len) {
                        const span = self.tokenizer.input[stream.tokens[open].start..stream.tokens[close].end];
                        try self.serializeAs(stream.tokens[open].start, stream.tokens[close].end, try self.attributeText(span, contents, &parsed));
                    }
                    break :blk parsed;
                },
                .colon => blk: {
                    if (stream.peekAt(1).tag == .colon) {
                        // <pseudo-element-selector> = ':' <pseudo-class-selector>
                        if (ctx.real) return error.InvalidSelector;
                        stream.pos += 2;
                        const parsed = try self.parsePseudoElement(stream, pseudo_element);
                        pseudo_element = parsed.name;
                        break :blk .{ .PseudoElement = parsed };
                    }
                    const colon = stream.peek();
                    stream.advance();
                    const parsed = try self.parsePseudoClass(stream, ctx, pseudo_element);
                    if (parsed == .PseudoElement) {
                        // A legacy one-colon pseudo-element (:before, ...).
                        if (ctx.real or pseudo_element != null) {
                            var dropped = parsed;
                            dropped.deinit(self.allocator);
                            return error.InvalidSelector;
                        }
                        pseudo_element = parsed.PseudoElement.name;
                        // CSSOM 5.2 step 4: "::" followed by its name.
                        try self.serializeAs(colon.start, colon.start, ":");
                    }
                    break :blk parsed;
                },
                else => break,
            };
            simples.append(self.scratch, simple) catch |err| {
                simple.deinit(self.allocator);
                return err;
            };
        }

        if (simples.items.len == 0) return error.InvalidSelector;
        // CSSOM 5.2 steps 1-2: a universal selector serializes only as the
        // compound's one simple selector, or with a prefix CSSOM keeps; a
        // prefix CSSOM leaves out (ResolvedType.drop_prefix) goes.
        if (type_selector) |resolved| if (self.anb_rewrites != null) {
            const others = simples.items.len - 1 - @intFromBool(resolved.uri != null);
            const unprefixed = resolved.prefix_end == resolved.start or resolved.drop_prefix;
            if (resolved.simple == .Universal and unprefixed and others > 0) {
                try self.serializeAs(resolved.start, resolved.end, "");
            } else if (resolved.drop_prefix) try self.serializeAs(resolved.start, resolved.prefix_end, "");
        };
        if (type_selector == null) if (self.namespaces) |ns| if (ns.default) |uri| {
            var after = stream.*;
            _ = after.skipWhitespace();
            if (!ctx.resist_default_namespace or !after.atEnd()) {
                // CSS Namespaces 3 section 3: the omitted universal type
                // still imposes the default namespace on this compound.
                const owned = try self.ownUri(uri);
                try simples.insert(self.scratch, 0, .{ .NamespaceURI = .{ .uri = owned } });
            }
        };
        return CompoundSelector{
            .active_hover_quirk = !ctx.real and usesOnlyActiveOrHover(simples.items),
            .simple_selectors = try self.allocator.dupe(SimpleSelector, simples.items),
            .allocator = self.allocator,
        };
    }

    /// Quirks Mode 4.1's conditions on a compound's simple selectors: it uses
    /// :active or :hover, and nothing else - the universal selector being a
    /// type selector (Selectors 4 5.2).
    fn usesOnlyActiveOrHover(simples: []const SimpleSelector) bool {
        var uses = false;
        for (simples) |simple| switch (simple) {
            .NamespaceURI => {}, // An implicit namespace is not an explicit universal.
            .PseudoClass => |pseudo| switch (pseudo.kind) {
                .Active, .Hover => uses = true,
                else => return false,
            },
            else => return false,
        };
        return uses;
    }

    /// <type-selector> = <wq-name> | <ns-prefix>? '*', where
    /// <wq-name> = <ns-prefix>? <ident-token> and
    /// <ns-prefix> = [ <ident-token> | '*' ]? '|' - no whitespace inside.
    /// Null when the compound starts with no type selector.
    const ResolvedType = struct {
        simple: SimpleSelector,
        uri: ?[]const u8 = null,
        /// The source span of the whole type selector, and where its
        /// namespace prefix (with its "|") ends - `start` with none.
        start: usize = 0,
        prefix_end: usize = 0,
        end: usize = 0,
        /// CSSOM 5.2 leaves the written prefix out: `*|` with no default
        /// namespace declared, or a prefix that maps to the default
        /// namespace (css/cssom/serialize-namespaced-type-selectors.html:
        /// `*|e` is "e" unless a default namespace is declared,
        /// `nsdefault|e` is "e" - Chrome, Firefox and Safari).
        drop_prefix: bool = false,
    };

    fn ownUri(self: *Parser, uri: []const u8) ParserError![]const u8 {
        const owned = try self.allocator.dupe(u8, uri);
        errdefer self.allocator.free(owned);
        try self.strings.append(self.allocator, owned);
        return owned;
    }

    fn namespaceUri(self: *Parser, prefix: []const u8) ParserError![]const u8 {
        const resolver = self.namespaces orelse return error.InvalidSelector;
        const uri = resolver.resolve(resolver.context, prefix) orelse return error.InvalidSelector;
        return self.ownUri(uri);
    }

    fn parseTypeSelector(self: *Parser, stream: *Stream) ParserError!?ResolvedType {
        const t0 = stream.peek();
        const t1 = stream.peekAt(1);
        const t2 = stream.peekAt(2);

        const default_uri: ?[]const u8 = if (self.namespaces) |ns| ns.default else null;
        // ns-prefix '|' followed by a name or '*'.
        if (t1.isDelim('|') and (t0.tag == .ident or t0.isDelim('*'))) {
            if (t2.tag != .ident and !t2.isDelim('*')) return error.InvalidSelector;
            // Selectors 4 section 5.3: an undeclared prefix is invalid.
            const uri = if (t0.tag == .ident) try self.namespaceUri(t0.value) else null;
            stream.pos += 3;
            const drop = if (uri) |u| (if (default_uri) |d| std.mem.eql(u8, u, d) else false) else default_uri == null;
            return .{ .simple = try self.typeOrUniversal(t2, .any), .uri = uri, .start = t0.start, .prefix_end = t1.end, .end = t2.end, .drop_prefix = drop };
        }
        if (t0.isDelim('|')) {
            if (t1.tag != .ident and !t1.isDelim('*')) return error.InvalidSelector;
            stream.pos += 2;
            return .{ .simple = try self.typeOrUniversal(t1, .none), .start = t0.start, .prefix_end = t0.end, .end = t1.end };
        }
        if (t0.tag == .ident or t0.isDelim('*')) {
            stream.advance();
            const uri = if (default_uri) |value| try self.ownUri(value) else null;
            return .{ .simple = try self.typeOrUniversal(t0, .any), .uri = uri, .start = t0.start, .prefix_end = t0.start, .end = t0.end };
        }
        return null;
    }

    fn typeOrUniversal(self: *Parser, name: Token, namespace: NamespaceConstraint) ParserError!SimpleSelector {
        if (name.tag != .ident) return .{ .Universal = .{ .namespace = namespace } };
        return .{ .Type = .{ .tag_name = name.value, .lower_name = try self.lowercase(name.value), .namespace = namespace } };
    }

    // ========================================================================
    // Attribute selectors
    // ========================================================================

    /// <attribute-selector> = '[' <wq-name> ']' |
    ///   '[' <wq-name> <attr-matcher> [ <string-token> | <ident-token> ]
    ///   <attr-modifier>? ']'
    /// over the block's contents (whitespace allowed between the parts, not
    /// inside the name or the matcher).
    fn attributeSimple(self: *Parser, attribute: AttributeSelector, uri: ?[]const u8) ParserError!SimpleSelector {
        const resolved = uri orelse return .{ .Attribute = attribute };
        const Box = @typeInfo(@FieldType(SimpleSelector, "NamespacedAttribute")).pointer.child;
        const boxed = try self.allocator.create(Box);
        boxed.* = .{ .uri = resolved, .attribute = attribute };
        return .{ .NamespacedAttribute = boxed };
    }

    fn parseAttribute(self: *Parser, contents: []const Token) ParserError!SimpleSelector {
        var stream = Stream{ .tokens = contents };
        _ = stream.skipWhitespace();

        // <wq-name>
        var namespace: NamespaceConstraint = .none;
        var uri: ?[]const u8 = null;
        const t0 = stream.peek();
        const t1 = stream.peekAt(1);
        const t2 = stream.peekAt(2);
        const name_token: Token = if (t0.isDelim('*') and t1.isDelim('|')) blk: {
            if (t2.tag != .ident) return error.InvalidSelector;
            namespace = .any;
            stream.pos += 3;
            break :blk t2;
        } else if (t0.isDelim('|') and t1.tag == .ident) blk: {
            stream.pos += 2;
            break :blk t1;
        } else if (t0.tag == .ident) blk: {
            // ident '|' ident is a named prefix; ident '|' '=' is the
            // attribute's unprefixed name and its dash-match operator.
            if (t1.isDelim('|') and t2.tag == .ident) {
                uri = try self.namespaceUri(t0.value);
                stream.pos += 3;
                break :blk t2;
            }
            stream.advance();
            break :blk t0;
        } else return error.InvalidSelector;

        const lower_name = try self.lowercase(name_token.value);
        var selector = AttributeSelector{
            .name = name_token.value,
            .lower_name = lower_name,
            .namespace = namespace,
            .matcher = .Presence,
            .html_case_insensitive_value = isHtmlCaseInsensitiveValueAttribute(lower_name),
        };

        _ = stream.skipWhitespace();
        if (stream.atEnd()) return self.attributeSimple(selector, uri);

        // <attr-matcher> = [ '~' | '|' | '^' | '$' | '*' ]? '='
        const m0 = stream.peek();
        if (m0.tag != .delim) return error.InvalidSelector;
        var operator: u21 = '=';
        if (m0.delim != '=') {
            if (!stream.peekAt(1).isDelim('=')) return error.InvalidSelector;
            operator = m0.delim;
            stream.advance();
        }
        stream.advance();
        _ = stream.skipWhitespace();

        // [ <string-token> | <ident-token> ]
        const value_token = stream.peek();
        if (value_token.tag != .string and value_token.tag != .ident) return error.InvalidSelector;
        const value = value_token.value;
        stream.advance();
        selector.matcher = switch (operator) {
            '=' => .{ .Exact = .{ .value = value } },
            '~' => .{ .Includes = .{ .value = value } },
            '|' => .{ .DashMatch = .{ .value = value } },
            '^' => .{ .Prefix = .{ .value = value } },
            '$' => .{ .Suffix = .{ .value = value } },
            '*' => .{ .Substring = .{ .value = value } },
            else => return error.InvalidSelector,
        };

        // <attr-modifier> = i | s, ASCII case-insensitive (3.7).
        _ = stream.skipWhitespace();
        if (!stream.atEnd()) {
            const modifier = stream.peek();
            if (modifier.tag != .ident) return error.InvalidSelector;
            if (std.ascii.eqlIgnoreCase(modifier.value, "i")) {
                selector.case = .insensitive;
            } else if (std.ascii.eqlIgnoreCase(modifier.value, "s")) {
                selector.case = .sensitive;
            } else return error.InvalidSelector;
            stream.advance();
            _ = stream.skipWhitespace();
        }
        if (!stream.atEnd()) return error.InvalidSelector;
        return self.attributeSimple(selector, uri);
    }

    // ========================================================================
    // Pseudo-classes
    // ========================================================================

    /// After ':': <pseudo-class-selector> = ':' <ident-token> |
    /// ':' <function-token> <any-value> ')' - or a legacy one-colon
    /// pseudo-element. `after_pseudo_element` is the pseudo-element this
    /// compound already has: only some pseudo-classes may follow one.
    fn parsePseudoClass(self: *Parser, stream: *Stream, ctx: Context, after_pseudo_element: ?[]const u8) ParserError!SimpleSelector {
        const token = stream.peek();
        switch (token.tag) {
            .ident => {
                stream.advance();
                const name = token.value;
                // 16: <legacy-pseudo-element-selector> = ':' [before | after
                // | first-line | first-letter], never a pseudo-class.
                for ([_][]const u8{ "before", "after", "first-line", "first-letter" }) |legacy| {
                    if (std.ascii.eqlIgnoreCase(name, legacy)) return .{ .PseudoElement = .{ .name = legacy } };
                }
                const kind = simplePseudoClass(name) orelse return error.InvalidSelector;
                // The UA-only pseudo-classes are unknown to author style.
                if (kind == .InternalListBox and !self.user_agent) return error.InvalidSelector;
                // After a pseudo-element in this compound, or in a logical
                // combination that follows one.
                const after = after_pseudo_element orelse ctx.after_pseudo_element;
                if (after) |pseudo| if (!allowedAfterPseudoElement(pseudo, kind)) return error.InvalidSelector;
                // View Transitions 1 §3.1: after a named view transition
                // pseudo-element - or in a logical combination after one -
                // :only-child tests that pseudo-element in its tree.
                const follows_view_transition = if (after) |pseudo| isNamedViewTransitionName(pseudo) else false;
                if (kind == .OnlyChild and follows_view_transition) return .{ .PseudoClass = .{ .kind = .PseudoElementOnlyChild } };
                return .{ .PseudoClass = .{ .kind = kind } };
            },
            .function => {
                try self.enterFunctionBlock();
                defer self.block_depth -= 1;
                const close = try self.matchingClose(stream.tokens, stream.pos);
                const args = stream.tokens[stream.pos + 1 .. close];
                stream.pos = if (close < stream.tokens.len) close + 1 else close;
                const after = after_pseudo_element orelse ctx.after_pseudo_element;
                var inner = ctx;
                inner.after_pseudo_element = after;
                const kind = try self.functionalPseudoClass(token.value, args, inner);
                var selector = PseudoClassSelector{ .kind = kind };
                if (after) |pseudo| if (!allowedAfterPseudoElement(pseudo, kind)) {
                    selector.deinit(self.allocator);
                    return error.InvalidSelector;
                };
                // CSSOM 5.2: an argument that is no selector list or An+B
                // (those serialize themselves) without the whitespace
                // around it (selectorSerialize.html ":lang( ja )").
                if (kind == .Lang or kind == .Dir) self.trimSpan(args) catch |err| {
                    selector.deinit(self.allocator);
                    return err;
                };
                return .{ .PseudoClass = selector };
            },
            else => return error.InvalidSelector,
        }
    }

    /// Open a function block (a functional pseudo-class's or pseudo-
    /// element's arguments), or fail the whole selector past
    /// `max_nested_blocks` (`too_deep`).
    fn enterFunctionBlock(self: *Parser) ParserError!void {
        if (self.block_depth >= max_nested_blocks) {
            self.too_deep = true;
            return error.InvalidSelector;
        }
        self.block_depth += 1;
    }

    /// The non-functional pseudo-classes, by name (ASCII case-insensitive,
    /// Selectors 4 3.5). Null for one Crane does not support, which makes the
    /// selector invalid (3.9: "UAs must treat as invalid any pseudo-classes
    /// ... for which they have no usable level of support").
    fn simplePseudoClass(name: []const u8) ?PseudoClassKind {
        const Entry = struct { []const u8, PseudoClassKind };
        const table = [_]Entry{
            .{ "first-child", .FirstChild },             .{ "last-child", .LastChild },
            .{ "only-child", .OnlyChild },               .{ "first-of-type", .FirstOfType },
            .{ "last-of-type", .LastOfType },            .{ "only-of-type", .OnlyOfType },
            .{ "empty", .Empty },                        .{ "root", .Root },
            .{ "scope", .Scope },                        .{ "any-link", .AnyLink },
            .{ "link", .Link },                          .{ "visited", .Visited },
            .{ "hover", .Hover },                        .{ "active", .Active },
            .{ "focus", .Focus },                        .{ "focus-visible", .FocusVisible },
            .{ "focus-within", .FocusWithin },           .{ "enabled", .Enabled },
            .{ "disabled", .Disabled },                  .{ "read-only", .ReadOnly },
            .{ "read-write", .ReadWrite },               .{ "checked", .Checked },
            .{ "valid", .Valid },                        .{ "invalid", .Invalid },
            .{ "default", .Default },                    .{ "indeterminate", .Indeterminate },
            .{ "required", .Required },                  .{ "optional", .Optional },
            .{ "in-range", .InRange },                   .{ "out-of-range", .OutOfRange },
            .{ "placeholder-shown", .PlaceholderShown }, .{ "autofill", .Autofill },
            // Appendix B: a legacy selector alias of :autofill.
            .{ "-webkit-autofill", .Autofill },          .{ "user-valid", .UserValid },
            .{ "user-invalid", .UserInvalid },           .{ "open", .Open },
            .{ "popover-open", .PopoverOpen },           .{ "modal", .Modal },
            .{ "fullscreen", .Fullscreen },              .{ "playing", .Playing },
            .{ "paused", .Paused },                      .{ "seeking", .Seeking },
            .{ "buffering", .Buffering },                .{ "stalled", .Stalled },
            .{ "muted", .Muted },                        .{ "volume-locked", .VolumeLocked },
            .{ "heading", .{ .Heading = 0b111111111 } }, .{ "target", .Target },
            .{ "defined", .Defined },                    .{ "host", .{ .Host = null } },
            .{ "-internal-list-box", .InternalListBox },
        };
        for (table) |entry| {
            if (std.ascii.eqlIgnoreCase(name, entry[0])) return entry[1];
        }
        return null;
    }

    /// 3.6.3: "This specification allows any pseudo-element to be followed
    /// by any combination of the logical combination pseudo-classes and the
    /// user action pseudo-classes." ::part() (CSS Shadow Parts) also allows
    /// the pseudo-classes that are not tree-structural.
    ///
    /// The view transition pseudo-elements allow no user action
    /// pseudo-class, and the named ones :only-child (View Transitions 1
    /// §3.1, the pseudo-element tree). Chrome, Firefox and Safari agree
    /// (wpt.fyi 2358bd4835, css/css-view-transitions/parsing/
    /// pseudo-elements-{valid,valid-with-classes,invalid}.html): Blink's
    /// IsPseudoClassValidAfterPseudoElement takes only :only-child for them.
    ///
    /// ::slotted() and the highlight pseudo-elements take none but the
    /// logical combinations: Chrome, Firefox and Safari reject
    /// `::slotted(*):hover` and `::selection:hover` (wpt.fyi 2358bd4835,
    /// css/css-shadow/slotted-parsing.html, css/css-pseudo/parsing/
    /// highlight-pseudos.html).
    fn allowedAfterPseudoElement(pseudo_element: []const u8, kind: PseudoClassKind) bool {
        // CSS Multicol 2 ::column takes no user action pseudo-class either
        // (all three: css/css-multicol/parsing/column-pseudo-invalid.html).
        if (std.mem.eql(u8, pseudo_element, "slotted") or std.mem.eql(u8, pseudo_element, "column") or isHighlightPseudoElement(pseudo_element)) return switch (kind) {
            .Is, .Where, .Not => true,
            else => false,
        };
        const view_transition_root = std.mem.eql(u8, pseudo_element, "view-transition");
        if (view_transition_root or isNamedViewTransitionName(pseudo_element)) return switch (kind) {
            .Is, .Where, .Not => true,
            .OnlyChild => !view_transition_root,
            else => false,
        };
        switch (kind) {
            .Hover, .Active, .Focus, .FocusVisible, .FocusWithin, .Is, .Where, .Not => return true,
            .FirstChild, .LastChild, .OnlyChild, .FirstOfType, .LastOfType, .OnlyOfType, .Empty, .Root, .NthChild, .NthLastChild, .NthOfType, .NthLastOfType, .Has, .Scope, .Host => return false,
            // The element-backed pseudo-elements - ::part() and HTML's
            // ::details-content - take the other pseudo-classes, :lang()
            // among them (css/css-conditional/js/
            // CSS-supports-details-content-pseudo-parsing.html).
            else => return isElementBacked(pseudo_element),
        }
    }

    /// CSS Pseudo 4 §4.2: the element-backed pseudo-elements Crane knows.
    fn isElementBacked(pseudo_element: []const u8) bool {
        return std.mem.eql(u8, pseudo_element, "part") or std.mem.eql(u8, pseudo_element, "details-content");
    }

    /// A functional pseudo-class `name(` over its arguments `args`.
    fn functionalPseudoClass(self: *Parser, name: []const u8, args: []const Token, ctx: Context) ParserError!PseudoClassKind {
        const real = Context{ .real = true, .in_has = ctx.in_has };
        const logical = Context{ .real = true, .in_has = ctx.in_has, .resist_default_namespace = true, .after_pseudo_element = ctx.after_pseudo_element, .compound_only = ctx.compound_only };
        if (std.ascii.eqlIgnoreCase(name, "not")) {
            // 4.3: :not(<complex-real-selector-list>).
            return .{ .Not = try self.boxedList(args, logical, .{ .forgiving = false, .relative = false }) };
        }
        if (std.ascii.eqlIgnoreCase(name, "is")) {
            return .{ .Is = try self.boxedList(args, logical, .{ .forgiving = true, .relative = false }) };
        }
        if (std.ascii.eqlIgnoreCase(name, "where")) {
            return .{ .Where = try self.boxedList(args, logical, .{ .forgiving = true, .relative = false }) };
        }
        if (std.ascii.eqlIgnoreCase(name, "has")) {
            // 4.5: "The :has() pseudo-class cannot be nested; :has() is not
            // valid within :has()", and its argument is a
            // <relative-selector-list> (unforgiving since 2022 - all three
            // engines).
            if (ctx.in_has) return error.InvalidSelector;
            return .{ .Has = try self.boxedList(args, .{ .real = true, .in_has = true }, .{ .forgiving = false, .relative = true }) };
        }
        if (std.ascii.eqlIgnoreCase(name, "nth-child") or std.ascii.eqlIgnoreCase(name, "nth-last-child")) {
            var stream = Stream{ .tokens = args };
            var pattern = try parseAnPlusB(&stream);
            errdefer if (pattern.of) |list| {
                list.releaseBoxed();
            };
            _ = stream.skipWhitespace();
            const anb_end = stream.pos;
            if (!stream.atEnd()) {
                // 13.3.1: :nth-child(<an+b> [of <complex-real-selector-list>]?)
                const of = stream.peek();
                if (of.tag != .ident or !std.ascii.eqlIgnoreCase(of.value, "of")) return error.InvalidSelector;
                stream.advance();
                // CSSOM: "of", one space, the selector list (whose items trim
                // their own whitespace).
                _ = stream.skipWhitespace();
                if (!stream.atEnd()) try self.serializeAs(of.end, stream.peek().start, " ");
                pattern.of = try self.boxedList(args[stream.pos..], real, .{ .forgiving = false, .relative = false });
            }
            try self.recordAnB(args, anb_end, pattern, pattern.of != null);
            return if (std.ascii.eqlIgnoreCase(name, "nth-child")) .{ .NthChild = pattern } else .{ .NthLastChild = pattern };
        }
        if (std.ascii.eqlIgnoreCase(name, "nth-of-type") or std.ascii.eqlIgnoreCase(name, "nth-last-of-type")) {
            var stream = Stream{ .tokens = args };
            const pattern = try parseAnPlusB(&stream);
            _ = stream.skipWhitespace();
            if (!stream.atEnd()) return error.InvalidSelector;
            try self.recordAnB(args, stream.pos, pattern, false);
            return if (std.ascii.eqlIgnoreCase(name, "nth-of-type")) .{ .NthOfType = pattern } else .{ .NthLastOfType = pattern };
        }
        if (std.ascii.eqlIgnoreCase(name, "lang")) return .{ .Lang = try self.parseLanguageRanges(args) };
        if (std.ascii.eqlIgnoreCase(name, "dir")) {
            // 7.1: "The argument to :dir() must be a single identifier".
            const ident = try singleToken(args, .ident);
            return .{ .Dir = if (std.ascii.eqlIgnoreCase(ident.value, "ltr")) .ltr else if (std.ascii.eqlIgnoreCase(ident.value, "rtl")) .rtl else .other };
        }
        if (std.ascii.eqlIgnoreCase(name, "state")) {
            // HTML: ":state(<custom-ident>)".
            const state = (try singleToken(args, .ident)).value;
            // CSSOM 5.2: the argument serializes without the whitespace
            // around it (custom-elements/state/state-pseudo-class.html in all
            // three browsers).
            try self.trimSpan(args);
            return .{ .State = state };
        }
        if (std.ascii.eqlIgnoreCase(name, "heading")) return .{ .Heading = try parseHeadingLevels(args) };
        if (std.ascii.eqlIgnoreCase(name, "host")) {
            // CSS Scoping 3.2.1: :host(<compound-selector>).
            return .{ .Host = try self.compoundArgument(args, real) };
        }
        // :host-context() (CSS Scoping 3.2.1) is invalid here, as in Firefox
        // and Safari - only Chrome parses it (wpt.fyi cc74d2669f,
        // css/css-shadow/host-context-parsing.html: ":host-context(.a)"
        // valid PASS/FAIL/FAIL), and the CSSWG marks it at risk.
        return error.InvalidSelector;
    }

    /// A selector list in a block of its own, owned by the pseudo-class.
    fn boxedList(self: *Parser, tokens: []const Token, ctx: Context, kind: ListKind) ParserError!*SelectorList {
        const list = try self.allocator.create(SelectorList);
        errdefer self.allocator.destroy(list);
        list.* = try self.parseList(tokens, ctx, kind);
        return list;
    }

    /// A <compound-selector> argument (:host(), ::slotted()),
    /// as a one-selector list.
    fn compoundArgument(self: *Parser, tokens: []const Token, ctx_in: Context) ParserError!*SelectorList {
        var ctx = ctx_in;
        ctx.compound_only = true;
        var stream = Stream{ .tokens = tokens };
        _ = stream.skipWhitespace();
        const start = stream.pos;
        if (stream.atEnd()) return error.InvalidSelector;
        var compound = try self.parseCompound(&stream, ctx);
        compound.deinit();
        _ = stream.skipWhitespace();
        if (!stream.atEnd()) return error.InvalidSelector;
        // Parsed once to validate; parse the same tokens as a complex
        // selector of one compound, which is what matching takes.
        return self.boxedList(tokens[start..], ctx, .{ .forgiving = false, .relative = false });
    }

    /// The only token of `args` (whitespace around it allowed), of `tag`.
    fn singleToken(args: []const Token, tag: Token.Tag) ParserError!Token {
        var stream = Stream{ .tokens = args };
        _ = stream.skipWhitespace();
        const token = stream.peek();
        if (token.tag != tag) return error.InvalidSelector;
        stream.advance();
        _ = stream.skipWhitespace();
        if (!stream.atEnd()) return error.InvalidSelector;
        return token;
    }

    /// 7.2: :lang() takes "a comma-separated list of one or more language
    /// ranges", each a valid <ident> or <string>.
    fn parseLanguageRanges(self: *Parser, args: []const Token) ParserError![]const []const u8 {
        var ranges: std.ArrayList([]const u8) = .empty;
        defer ranges.deinit(self.scratch);
        var stream = Stream{ .tokens = args };
        while (true) {
            _ = stream.skipWhitespace();
            const token = stream.peek();
            if (token.tag != .ident and token.tag != .string) return error.InvalidSelector;
            try ranges.append(self.scratch, token.value);
            stream.advance();
            _ = stream.skipWhitespace();
            if (stream.atEnd()) break;
            if (stream.peek().tag != .comma) return error.InvalidSelector;
            stream.advance();
        }
        return try self.allocator.dupe([]const u8, ranges.items);
    }

    /// HTML :heading(<integer>#), CSS Values 4 integer syntax. Keep only
    /// levels 1-9 in the mask - the levels HTML's computed heading level
    /// gives (4.3.11.1: h1-h6 plus the heading offset, at most 9) - while
    /// accepting every syntactically valid integer.
    fn parseHeadingLevels(args: []const Token) ParserError!u9 {
        var levels: u9 = 0;
        var stream = Stream{ .tokens = args };
        while (true) {
            _ = stream.skipWhitespace();
            const token = stream.peek();
            if (token.tag != .number or !token.is_integer) return error.InvalidSelector;
            if (token.number >= 1 and token.number <= 9) levels |= @as(u9, 1) << @as(u4, @intFromFloat(token.number - 1));
            stream.advance();
            _ = stream.skipWhitespace();
            if (stream.atEnd()) return levels;
            if (stream.peek().tag != .comma) return error.InvalidSelector;
            stream.advance();
        }
    }

    // ========================================================================
    // Pseudo-elements
    // ========================================================================

    /// After '::': a pseudo-element - its name (lowercase) and the argument
    /// of ::slotted() or ::part() - or an error for one Crane does not know.
    /// `after` is the pseudo-element already in the compound: 3.6.4 allows
    /// only defined sub-pseudo-elements after one.
    fn parsePseudoElement(self: *Parser, stream: *Stream, after: ?[]const u8) ParserError!PseudoElementSelector {
        const token = stream.peek();
        var pseudo: PseudoElementSelector = .{ .name = "" };
        errdefer pseudo.deinit(self.allocator);
        pseudo.name = switch (token.tag) {
            .ident => blk: {
                stream.advance();
                if (knownPseudoElement(token.value, &plain_pseudo_elements)) |known| break :blk known;
                // Appendix B: "All other pseudo-elements whose names begin
                // with "-webkit-" ... and that are not functional notations
                // must be treated as valid at parse time."
                if (!self.support_check and token.value.len > 8 and std.ascii.startsWithIgnoreCase(token.value, "-webkit-")) {
                    // ... and serialize lowercase, as any pseudo-element
                    // name (css/selectors/webkit-pseudo-element.html in all
                    // three browsers): the source text lowercased, so an
                    // escape stays an escape.
                    try self.serializeAs(token.start, token.end, try self.lowercase(self.tokenizer.input[token.start..token.end]));
                    break :blk try self.lowercase(token.value);
                }
                return error.InvalidSelector;
            },
            .function => blk: {
                try self.enterFunctionBlock();
                defer self.block_depth -= 1;
                const known = knownPseudoElement(token.value, &functional_pseudo_elements) orelse return error.InvalidSelector;
                const close = try self.matchingClose(stream.tokens, stream.pos);
                const args = stream.tokens[stream.pos + 1 .. close];
                stream.pos = if (close < stream.tokens.len) close + 1 else close;
                try self.parsePseudoElementArgument(known, args, &pseudo);
                // ::slotted()'s selector list trims itself.
                if (!std.mem.eql(u8, known, "slotted")) try self.trimSpan(args);
                break :blk known;
            },
            else => return error.InvalidSelector,
        };
        const name = pseudo.name;
        if (after) |first| {
            // ::before::marker and ::after::marker; the tree-abiding and
            // element-backed pseudo-elements of a ::slotted() element - not
            // ::first-line, ::first-letter or a highlight pseudo-element -
            // and any but ::slotted() and ::part() after ::part(); and CSS
            // Forms 1's ::picker(select) takes
            // ::before, ::after, ::marker, ::placeholder and
            // ::picker(select) (Chrome, Firefox and Safari: wpt.fyi
            // 2358bd4835, css/css-shadow/slotted-parsing.html,
            // css/css-forms/parsing/picker-select-pseudo-element.html).
            const ok = if (std.mem.eql(u8, first, "before") or std.mem.eql(u8, first, "after"))
                std.mem.eql(u8, name, "marker")
            else if (std.mem.eql(u8, first, "slotted"))
                !std.mem.eql(u8, name, "slotted") and !std.mem.eql(u8, name, "part") and
                    !std.mem.eql(u8, name, "first-line") and !std.mem.eql(u8, name, "first-letter") and
                    !isHighlightPseudoElement(name)
            else if (isElementBacked(first))
                // ::part() takes ::first-line, ::first-letter and the
                // highlight pseudo-elements (css/selectors/parsing/
                // parse-part.html, css/css-pseudo/parsing/highlight-pseudos.html:
                // valid in all three).
                !std.mem.eql(u8, name, "slotted") and !std.mem.eql(u8, name, "part")
            else if (std.mem.eql(u8, first, "picker"))
                knownPseudoElement(name, &.{ "before", "after", "marker", "placeholder", "picker" }) != null
            else
                false;
            if (!ok) return error.InvalidSelector;
        }
        return pseudo;
    }

    /// CSS Pseudo 4 §3: the highlight pseudo-elements.
    fn isHighlightPseudoElement(name: []const u8) bool {
        for ([_][]const u8{ "selection", "target-text", "spelling-error", "grammar-error", "highlight", "search-text" }) |h| {
            if (std.mem.eql(u8, name, h)) return true;
        }
        return false;
    }

    const plain_pseudo_elements = [_][]const u8{
        "before",          "after",       "first-line", "first-letter",         "marker",
        "placeholder",     "selection",   "backdrop",   "file-selector-button", "grammar-error",
        "spelling-error",  "target-text", "cue",        "details-content",      "search-text",
        "checkmark",       "picker-icon", "column",     "scroll-marker",        "scroll-marker-group",
        "view-transition",
    };

    const functional_pseudo_elements = [_][]const u8{
        "slotted",             "part",                  "highlight",
        "cue",                 "view-transition-group", "view-transition-image-pair",
        "view-transition-old", "view-transition-new",   "picker",
        "scroll-button",
    };

    fn knownPseudoElement(name: []const u8, table: []const []const u8) ?[]const u8 {
        for (table) |known| if (std.ascii.eqlIgnoreCase(name, known)) return known;
        return null;
    }

    /// ::slotted(<compound-selector>), ::part(<ident>+), ::highlight(<ident>);
    /// the others need some argument. ::slotted()'s compound and ::part()'s
    /// names are kept in `pseudo` for matching.
    fn parsePseudoElementArgument(self: *Parser, name: []const u8, args: []const Token, pseudo: *PseudoElementSelector) ParserError!void {
        if (std.mem.eql(u8, name, "slotted")) {
            pseudo.argument = try self.compoundArgument(args, .{ .real = true });
            return;
        }
        var stream = Stream{ .tokens = args };
        _ = stream.skipWhitespace();
        if (stream.atEnd()) return error.InvalidSelector;
        if (std.mem.eql(u8, name, "part")) {
            var names: std.ArrayList([]const u8) = .empty;
            defer names.deinit(self.scratch);
            while (!stream.atEnd()) {
                if (stream.peek().tag != .ident) return error.InvalidSelector;
                try names.append(self.scratch, stream.peek().value);
                stream.advance();
                _ = stream.skipWhitespace();
            }
            pseudo.part_names = try self.allocator.dupe([]const u8, names.items);
        } else if (std.mem.eql(u8, name, "highlight")) {
            pseudo.name_argument = (try singleToken(args, .ident)).value;
        } else if (std.mem.eql(u8, name, "picker")) {
            // CSS Forms 1: ::picker(<form-control-identifier>), `select`
            // the one identifier (ASCII case-insensitive), which CSSOM
            // serializes lowercase (picker-select-pseudo-element.html).
            const identifier = try singleToken(args, .ident);
            if (!std.ascii.eqlIgnoreCase(identifier.value, "select")) return error.InvalidSelector;
            try self.serializeAs(identifier.start, identifier.end, "select");
        } else if (std.mem.eql(u8, name, "scroll-button")) {
            // CSS Overflow 5 §3.2: ::scroll-button( '*' |
            // <scroll-button-direction> ) - one argument; anything else
            // (a string, a number, two directions, an unknown word) is an
            // invalid selector, as in Chrome, the browser that ships it
            // (css/css-overflow/parsing/scroll-buttons-invalid.html). The
            // keyword serializes lowercase, as ::picker()'s does.
            const token = stream.peek();
            stream.advance();
            _ = stream.skipWhitespace();
            if (!stream.atEnd()) return error.InvalidSelector;
            if (token.tag == .delim and token.delim == '*') return;
            if (token.tag != .ident) return error.InvalidSelector;
            const direction = knownPseudoElement(token.value, &scroll_button_directions) orelse return error.InvalidSelector;
            try self.serializeAs(token.start, token.end, direction);
        } else if (isNamedViewTransitionName(name)) {
            try self.parseViewTransitionArgument(&stream, pseudo);
        }
    }

    /// CSS Overflow 5 §3.2 <scroll-button-direction>: the physical and
    /// flow-relative directions, and prev / next.
    const scroll_button_directions = [_][]const u8{ "up", "down", "left", "right", "block-start", "block-end", "inline-start", "inline-end", "prev", "next" };

    /// View Transitions 2 §10.4: <pt-name-and-class-selector> =
    /// <pt-name-selector> <pt-class-selector>? | <pt-class-selector>, with
    /// <pt-name-selector> = '*' | <custom-ident> and <pt-class-selector> =
    /// ['.' <custom-ident>]+, "white space is forbidden" between the name
    /// and the classes and between the classes' components. An escaped
    /// `\*` is an ident token, the ordinary name "*".
    fn parseViewTransitionArgument(self: *Parser, stream: *Stream, pseudo: *PseudoElementSelector) ParserError!void {
        const first = stream.peek();
        if (first.tag == .delim and first.delim == '*') {
            stream.advance();
        } else if (first.tag == .ident) {
            if (!isPtCustomIdent(first.value)) return error.InvalidSelector;
            pseudo.name_argument = first.value;
            stream.advance();
        } else if (!(first.tag == .delim and first.delim == '.')) return error.InvalidSelector;
        var classes: std.ArrayList([]const u8) = .empty;
        defer classes.deinit(self.scratch);
        while (stream.peek().tag == .delim and stream.peek().delim == '.') {
            stream.advance();
            const class = stream.peek();
            if (class.tag != .ident or !isPtCustomIdent(class.value)) return error.InvalidSelector;
            try classes.append(self.scratch, class.value);
            stream.advance();
        }
        _ = stream.skipWhitespace();
        if (!stream.atEnd()) return error.InvalidSelector;
        if (classes.items.len != 0) pseudo.class_arguments = try self.allocator.dupe([]const u8, classes.items);
    }

    /// Values 4 §4.2 <custom-ident>: not a CSS-wide keyword nor `default`
    /// (ASCII case-insensitively).
    fn isPtCustomIdent(value: []const u8) bool {
        for ([_][]const u8{ "initial", "inherit", "unset", "revert", "revert-layer", "default" }) |excluded| {
            if (std.ascii.eqlIgnoreCase(value, excluded)) return false;
        }
        return true;
    }

    // ========================================================================
    // An+B
    // ========================================================================

    /// CSS Syntax 3 6.2 <an+b>, from the start of `stream` (leading
    /// whitespace allowed). Leaves the stream after the B part.
    fn parseAnPlusB(stream: *Stream) ParserError!NthPattern {
        _ = stream.skipWhitespace();
        const token = stream.peek();
        switch (token.tag) {
            .ident => {
                // odd | even
                if (std.ascii.eqlIgnoreCase(token.value, "odd")) {
                    stream.advance();
                    return .{ .a = 2, .b = 1 };
                }
                if (std.ascii.eqlIgnoreCase(token.value, "even")) {
                    stream.advance();
                    return .{ .a = 2, .b = 0 };
                }
                stream.advance();
                // -n... forms: A is -1.
                if (token.value.len > 0 and token.value[0] == '-') return nAndB(stream, -1, token.value[1..]);
                return nAndB(stream, 1, token.value);
            },
            .delim => {
                // '+'?† n ...: the '+' must touch the ident.
                if (token.delim != '+') return error.InvalidSelector;
                const ident = stream.peekAt(1);
                if (ident.tag != .ident or ident.value.len == 0 or ident.value[0] == '-') return error.InvalidSelector;
                stream.pos += 2;
                return nAndB(stream, 1, ident.value);
            },
            .number => {
                // <integer>: A is 0, B is the integer's value.
                if (!token.is_integer) return error.InvalidSelector;
                stream.advance();
                return .{ .a = 0, .b = clampInt(token.number) };
            },
            .dimension => {
                // <n-dimension> ... : A is the dimension's value.
                if (!token.is_integer) return error.InvalidSelector;
                stream.advance();
                return nAndB(stream, clampInt(token.number), token.value);
            },
            else => return error.InvalidSelector,
        }
    }

    /// The rest of an <an+b> whose A part is `a` and whose ident (or unit),
    /// without A's sign, is `unit`: "n", "n-", or "n-<digits>".
    fn nAndB(stream: *Stream, a: i32, unit: []const u8) ParserError!NthPattern {
        if (unit.len == 0 or (unit[0] != 'n' and unit[0] != 'N')) return error.InvalidSelector;
        const rest = unit[1..];
        if (rest.len == 0) {
            // n, optionally followed by <signed-integer> or
            // ['+' | '-'] <signless-integer>.
            const save = stream.pos;
            _ = stream.skipWhitespace();
            const next = stream.peek();
            if (next.tag == .number and next.is_integer and next.sign != .none) {
                stream.advance();
                return .{ .a = a, .b = clampInt(next.number) };
            }
            if (next.isDelim('+') or next.isDelim('-')) {
                stream.advance();
                _ = stream.skipWhitespace();
                const int = stream.peek();
                if (int.tag != .number or !int.is_integer or int.sign != .none) return error.InvalidSelector;
                stream.advance();
                // Browser probe Q26 (2026-10-27): all three clamp this
                // separate unsigned B token before applying its sign.
                const b = clampInt(int.number);
                return .{ .a = a, .b = if (next.delim == '-') -b else b };
            }
            stream.pos = save;
            return .{ .a = a, .b = 0 };
        }
        if (rest[0] != '-') return error.InvalidSelector;
        const digits = rest[1..];
        if (digits.len == 0) {
            // n- <signless-integer>: B is the negation of the integer.
            _ = stream.skipWhitespace();
            const int = stream.peek();
            if (int.tag != .number or !int.is_integer or int.sign != .none) return error.InvalidSelector;
            stream.advance();
            return .{ .a = a, .b = -clampInt(int.number) };
        }
        // n-<digits>: B is the digits, negated.
        for (digits) |d| if (!std.ascii.isDigit(d)) return error.InvalidSelector;
        // Chrome 156 + Safari 27 reject overflow in a joined n-<digits>;
        // Firefox 158 clamps it (integrator Q26 probe, 2026-10-27).
        // WebKit consumeANPlusB parses the signed suffix as an int.
        const value = std.fmt.parseInt(i32, rest, 10) catch return error.InvalidSelector;
        return .{ .a = a, .b = value };
    }

    /// CSSOM only (`anb_rewrites`): serialize the source span [start, end)
    /// as `text` - static, or in the parse's scratch memory - when the two
    /// differ.
    fn serializeAs(self: *Parser, start: usize, end: usize, text: []const u8) ParserError!void {
        const rewrites = self.anb_rewrites orelse return;
        if (std.mem.eql(u8, self.tokenizer.input[start..end], text)) return;
        try rewrites.append(self.scratch, .{ .start = start, .end = end, .literal = text });
    }

    /// CSSOM 5.2: a selector list's item, or a functional pseudo-class's
    /// non-list argument, serializes without the whitespace around it.
    fn trimSpan(self: *Parser, piece: []const Token) ParserError!void {
        if (self.anb_rewrites == null or piece.len == 0) return;
        var first: usize = 0;
        while (first < piece.len and piece[first].tag == .whitespace) first += 1;
        if (first == piece.len) return self.serializeAs(piece[0].start, piece[piece.len - 1].end, "");
        if (first > 0) try self.serializeAs(piece[0].start, piece[first].start, "");
        var last = piece.len - 1;
        while (piece[last].tag == .whitespace) last -= 1;
        if (last + 1 < piece.len) try self.serializeAs(piece[last].end, piece[piece.len - 1].end, "");
    }

    /// CSSOM 5.2 step 3: " > ", " + ", " ~ ", or a single space for the
    /// descendant combinator.
    fn combinatorText(combinator: Combinator) []const u8 {
        return switch (combinator) {
            .Child => " > ",
            .NextSibling => " + ",
            .SubsequentSibling => " ~ ",
            else => " ",
        };
    }

    /// CSSOM 5.2 "serialize a simple selector", attribute selector: "[",
    /// the namespace prefix and "|" unless it is the null namespace, the
    /// name, the matcher and the value serialized as a string, " i" or " s"
    /// for the modifier, "]". The prefix and the name are as written.
    /// The text is the source's when they are the same; else it is kept
    /// with the list's strings.
    fn attributeText(self: *Parser, span: []const u8, contents: []const Token, simple: *const SimpleSelector) ParserError![]const u8 {
        const attribute: *const AttributeSelector = switch (simple.*) {
            .Attribute => |*plain| plain,
            .NamespacedAttribute => |boxed| &boxed.attribute,
            else => invariant.fail(@src(), "parseAttribute makes only attribute selectors"),
        };
        var stream = Stream{ .tokens = contents };
        _ = stream.skipWhitespace();
        const input = self.tokenizer.input;
        const a = self.allocator;
        var out: std.ArrayList(u8) = .empty;
        defer out.deinit(a);
        try out.append(a, '[');
        const t0 = stream.peek();
        const t1 = stream.peekAt(1);
        const name_token = if (t0.isDelim('*') and t1.isDelim('|')) blk: {
            try out.appendSlice(a, "*|");
            break :blk stream.peekAt(2);
        } else if (t0.isDelim('|')) t1 else if (t0.tag == .ident and t1.isDelim('|') and stream.peekAt(2).tag == .ident) blk: {
            try out.appendSlice(a, input[t0.start..t0.end]);
            try out.append(a, '|');
            break :blk stream.peekAt(2);
        } else t0;
        try out.appendSlice(a, input[name_token.start..name_token.end]);
        const Matched = struct { operator: []const u8, value: []const u8 };
        const matched: ?Matched = switch (attribute.matcher) {
            .Presence => null,
            .Exact => |m| .{ .operator = "=", .value = m.value },
            .Includes => |m| .{ .operator = "~=", .value = m.value },
            .DashMatch => |m| .{ .operator = "|=", .value = m.value },
            .Prefix => |m| .{ .operator = "^=", .value = m.value },
            .Suffix => |m| .{ .operator = "$=", .value = m.value },
            .Substring => |m| .{ .operator = "*=", .value = m.value },
        };
        if (matched) |m| {
            try out.appendSlice(a, m.operator);
            try appendCssString(a, &out, m.value);
        }
        switch (attribute.case) {
            .default => {},
            .insensitive => try out.appendSlice(a, " i"),
            .sensitive => try out.appendSlice(a, " s"),
        }
        try out.append(a, ']');
        if (std.mem.eql(u8, out.items, span)) return span;
        const owned = try out.toOwnedSlice(a);
        self.strings.append(a, owned) catch |err| {
            a.free(owned);
            return err;
        };
        return owned;
    }

    fn recordAnB(self: *Parser, args: []const Token, end: usize, pattern: NthPattern, has_of: bool) ParserError!void {
        const rewrites = self.anb_rewrites orelse return;
        invariant.assert(end != 0, @src());
        const rewrite = AnBRewrite{ .start = args[0].start, .end = args[end - 1].end, .a = pattern.a, .b = pattern.b, .has_of = has_of };
        var buffer: [64]u8 = undefined;
        if (std.mem.eql(u8, rewrite.text(&buffer), self.tokenizer.input[rewrite.start..rewrite.end])) return;
        try rewrites.append(self.scratch, rewrite);
    }

    fn clampInt(value: f64) i32 {
        const max: f64 = std.math.maxInt(i32);
        const min: f64 = std.math.minInt(i32);
        return @intFromFloat(std.math.clamp(@trunc(value), min, max));
    }

    // ========================================================================
    // Utilities
    // ========================================================================

    /// `s` ASCII-lowercased: `s` itself when it has no uppercase ASCII, else
    /// a copy the parse's list owns.
    fn lowercase(self: *Parser, s: []const u8) ParserError![]const u8 {
        for (s) |c| {
            if (std.ascii.isUpper(c)) break;
        } else return s;
        const lowered = try std.ascii.allocLowerString(self.allocator, s);
        self.strings.append(self.allocator, lowered) catch |err| {
            self.allocator.free(lowered);
            return err;
        };
        return lowered;
    }
};

/// HTML 4.16.2: the attributes whose values an HTML element in an HTML
/// document matches ASCII case-insensitively, by (lowercase) name.
pub fn isHtmlCaseInsensitiveValueAttribute(lower_name: []const u8) bool {
    const names = [_][]const u8{
        "accept",  "accept-charset", "align",     "alink",      "axis",     "bgcolor",
        "charset", "checked",        "clear",     "codetype",   "color",    "compact",
        "declare", "defer",          "dir",       "direction",  "disabled", "enctype",
        "face",    "frame",          "hreflang",  "http-equiv", "lang",     "language",
        "link",    "media",          "method",    "multiple",   "nohref",   "noresize",
        "noshade", "nowrap",         "readonly",  "rel",        "rev",      "rules",
        "scope",   "scrolling",      "selected",  "shape",      "target",   "text",
        "type",    "valign",         "valuetype", "vlink",
    };
    for (names) |name| if (std.mem.eql(u8, lower_name, name)) return true;
    return false;
}

// ============================================================================
// Tests
// ============================================================================

const testing = @import("std").testing;

fn parseSelector(allocator: std.mem.Allocator, input: []const u8) !SelectorList {
    return parseSelectorList(allocator, input);
}

test "BacktrackingInfo - no combinators" {
    var selector = try parseSelector(testing.allocator, "div.class");
    defer selector.deinit();
    const complex = &selector.selectors[0];
    try testing.expect(!complex.backtracking.has_descendant_combinator);
    try testing.expect(!complex.backtracking.has_sibling_combinator);
    try testing.expect(complex.backtracking.first_descendant_index == null);
    try testing.expect(complex.backtracking.first_sibling_index == null);
}

test "BacktrackingInfo - descendant combinator" {
    var selector = try parseSelector(testing.allocator, "div p");
    defer selector.deinit();
    const complex = &selector.selectors[0];
    try testing.expect(complex.backtracking.has_descendant_combinator);
    try testing.expect(!complex.backtracking.has_sibling_combinator);
    try testing.expectEqual(@as(?usize, 0), complex.backtracking.first_descendant_index);
}

test "BacktrackingInfo - child combinator" {
    var selector = try parseSelector(testing.allocator, "div > p");
    defer selector.deinit();
    const complex = &selector.selectors[0];
    try testing.expect(!complex.backtracking.has_descendant_combinator);
    try testing.expect(!complex.backtracking.has_sibling_combinator);
}

test "BacktrackingInfo - sibling combinators" {
    var selector = try parseSelector(testing.allocator, "div + p");
    defer selector.deinit();
    const complex = &selector.selectors[0];
    try testing.expect(!complex.backtracking.has_descendant_combinator);
    try testing.expect(complex.backtracking.has_sibling_combinator);
    try testing.expectEqual(@as(?usize, 0), complex.backtracking.first_sibling_index);
}

test "BacktrackingInfo - mixed combinators" {
    var selector = try parseSelector(testing.allocator, "div > span p + a");
    defer selector.deinit();
    const complex = &selector.selectors[0];
    try testing.expect(complex.backtracking.has_descendant_combinator);
    try testing.expect(complex.backtracking.has_sibling_combinator);
}

test "BacktrackingInfo - ancestor ID detection" {
    var selector = try parseSelector(testing.allocator, "#header div p");
    defer selector.deinit();
    try testing.expect(selector.selectors[0].backtracking.has_ancestor_id);
}

test "getFailureRecovery - descendant combinator failure" {
    var selector = try parseSelector(testing.allocator, "div span p");
    defer selector.deinit();
    try testing.expectEqual(MatchResult.not_matched_restart_descendant, selector.selectors[0].getFailureRecovery(0));
}

test "getFailureRecovery - sibling combinator failure" {
    var selector = try parseSelector(testing.allocator, "div + p");
    defer selector.deinit();
    try testing.expectEqual(MatchResult.not_matched_restart_later_sibling, selector.selectors[0].getFailureRecovery(0));
}

test "getFailureRecovery - child combinator failure with descendant backup" {
    var selector = try parseSelector(testing.allocator, "div span > p");
    defer selector.deinit();
    try testing.expectEqual(MatchResult.not_matched_restart_descendant, selector.selectors[0].getFailureRecovery(1));
}

test "parse :target as a pseudo-class" {
    var selector = try parseSelector(testing.allocator, "div:target");
    defer selector.deinit();
    const simple = selector.selectors[0].compound.simple_selectors;
    try testing.expect(simple[simple.len - 1].PseudoClass.kind == .Target);
}

test "parse :state(ident) keeping its ident" {
    var selector = try parseSelector(testing.allocator, ":state(--green)");
    defer selector.deinit();
    const kind = selector.selectors[0].compound.simple_selectors[0].PseudoClass.kind;
    try testing.expectEqualStrings("--green", kind.State);
    try testing.expectError(error.InvalidSelector, parseSelector(testing.allocator, ":state()"));
    try testing.expectError(error.InvalidSelector, parseSelector(testing.allocator, ":state(1)"));
}

test "parse :nth-child(An+B of S), its selector list owned by the pseudo-class" {
    var selector = try parseSelector(testing.allocator, ":nth-child(2 of :state(--green), .x)");
    defer selector.deinit();
    const pattern = selector.selectors[0].compound.simple_selectors[0].PseudoClass.kind.NthChild;
    try testing.expectEqual(@as(i32, 0), pattern.a);
    try testing.expectEqual(@as(i32, 2), pattern.b);
    try testing.expectEqual(@as(usize, 2), pattern.of.?.selectors.len);

    var plain = try parseSelector(testing.allocator, ":nth-last-child(2n+1)");
    defer plain.deinit();
    try testing.expect(plain.selectors[0].compound.simple_selectors[0].PseudoClass.kind.NthLastChild.of == null);
}

test "the specificity of :nth-child(An+B of S) adds S's most specific selector" {
    var selector = try parseSelector(testing.allocator, ":nth-child(2 of #a, .b)");
    defer selector.deinit();
    const spec = selector.selectors[0].calculateSpecificity();
    try testing.expectEqual(@as(u32, 1), spec.id);
    try testing.expectEqual(@as(u32, 1), spec.class);
}

/// Parse `input`, which must be an invalid selector: whatever the parse made
/// before it failed is freed (std.testing.allocator fails the test if not).
fn expectInvalidSelector(input: []const u8) !void {
    if (parseSelector(testing.allocator, input)) |parsed| {
        var list = parsed;
        list.deinit();
        std.debug.print("parsed as valid: \"{s}\"\n", .{input});
        return error.TestUnexpectedResult;
    } else |_| {}
}

test "an attribute selector that fails after its name frees what it made" {
    // Each fails after the name was lowered into an allocation of its own
    // (leaks lane, 2026-10-02: 42 in dom/nodes/ParentNode-querySelector-All.html alone).
    try expectInvalidSelector("[Foo=]");
    try expectInvalidSelector("[foo=]");
    try expectInvalidSelector("[Foo bar]");
    try expectInvalidSelector("[FOO='bar' x]");
    try expectInvalidSelector("div [Foo~=]");
    // The success path still hands the name to the selector.
    var valid = try parseSelector(testing.allocator, "[Foo='bar' i]");
    defer valid.deinit();
    const attribute = valid.selectors[0].compound.simple_selectors[0].Attribute;
    try testing.expectEqualStrings("foo", attribute.lower_name);
    try testing.expectEqualStrings("Foo", attribute.name);
    try testing.expect(attribute.case == .insensitive);
}

test "a functional pseudo-class that fails frees its selector list and its block" {
    // Each parses part of an argument into a list before failing.
    try expectInvalidSelector(":not(.a ])");
    try expectInvalidSelector(":not([)");
    try expectInvalidSelector(":not(.a, %)");
    try expectInvalidSelector(":has(> .a, >)");
    try expectInvalidSelector(":nth-child(2 of .a, %)");
    try expectInvalidSelector(":nth-child(2 of [)");
    try expectInvalidSelector(":nth-last-child(2n+1 of .a .b %)");
    try expectInvalidSelector("div:not([foo=]):is(.a)");
    try expectInvalidSelector(":is(.a):not(.b) %");
    // The success path still owns each list.
    var valid = try parseSelector(testing.allocator, ":not(.a, [b]):is(.c):where(.d):has(> .e):nth-child(2 of .f)");
    defer valid.deinit();
    try testing.expectEqual(@as(usize, 5), valid.selectors[0].compound.simple_selectors.len);
}
