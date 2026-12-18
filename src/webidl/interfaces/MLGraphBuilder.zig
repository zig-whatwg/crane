//! Generated from: webnn.idl
//!
//! This file is AUTO-GENERATED. Do not edit manually.

const std = @import("std");
const runtime = @import("runtime");
const webidl = @import("webidl");
const MLGraphBuilderImpl = @import("impls").MLGraphBuilder;
const mixins = @import("mixins");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const MLTensor = @import("interfaces").MLTensor;
const MLLinearOptions = @import("dictionaries").MLLinearOptions;
const MLCumulativeSumOptions = @import("dictionaries").MLCumulativeSumOptions;
const MLLeakyReluOptions = @import("dictionaries").MLLeakyReluOptions;
const UnsignedLongOrSequenceOfUnsignedLong = @import("typedefs").UnsignedLongOrSequenceOfUnsignedLong;
const MLNamedOperands = @import("typedefs").MLNamedOperands;
const MLBatchNormalizationOptions = @import("dictionaries").MLBatchNormalizationOptions;
const MLResample2dOptions = @import("dictionaries").MLResample2dOptions;
const MLOperatorOptions = @import("dictionaries").MLOperatorOptions;
const MLGruOptions = @import("dictionaries").MLGruOptions;
const MLTriangularOptions = @import("dictionaries").MLTriangularOptions;
const USVString = @import("typedefs").USVString;
const MLOperandDescriptor = @import("dictionaries").MLOperandDescriptor;
const MLNumber = @import("typedefs").MLNumber;
const MLPadOptions = @import("dictionaries").MLPadOptions;
const MLInstanceNormalizationOptions = @import("dictionaries").MLInstanceNormalizationOptions;
const MLSliceOptions = @import("dictionaries").MLSliceOptions;
const MLOperand = @import("interfaces").MLOperand;
const MLContext = @import("interfaces").MLContext;
const MLOperandDataType = @import("enums").MLOperandDataType;
const MLScatterOptions = @import("dictionaries").MLScatterOptions;
const MLClampOptions = @import("dictionaries").MLClampOptions;
const AllowSharedBufferSource = @import("typedefs").AllowSharedBufferSource;
const MLEluOptions = @import("dictionaries").MLEluOptions;
const MLConv2dOptions = @import("dictionaries").MLConv2dOptions;
const MLHardSigmoidOptions = @import("dictionaries").MLHardSigmoidOptions;
const MLGatherOptions = @import("dictionaries").MLGatherOptions;
const MLArgMinMaxOptions = @import("dictionaries").MLArgMinMaxOptions;
const MLReverseOptions = @import("dictionaries").MLReverseOptions;
const MLSplitOptions = @import("dictionaries").MLSplitOptions;
const MLLstmCellOptions = @import("dictionaries").MLLstmCellOptions;
const MLGemmOptions = @import("dictionaries").MLGemmOptions;
const MLConvTranspose2dOptions = @import("dictionaries").MLConvTranspose2dOptions;
const MLLayerNormalizationOptions = @import("dictionaries").MLLayerNormalizationOptions;
const MLLstmOptions = @import("dictionaries").MLLstmOptions;
const MLPool2dOptions = @import("dictionaries").MLPool2dOptions;
const MLGruCellOptions = @import("dictionaries").MLGruCellOptions;
const MLReduceOptions = @import("dictionaries").MLReduceOptions;
const MLTransposeOptions = @import("dictionaries").MLTransposeOptions;
const MLGraph = @import("interfaces").MLGraph;

pub const MLGraphBuilder = struct {
    pub const Meta = struct {
        pub const name = "MLGraphBuilder";
        pub const is_mixin = false;
        pub const is_callback_interface = false;
        pub const spec_url: ?[]const u8 = null;
        pub const BaseType = null;
        pub const MixinTypes = &.{};
        pub const extended_attributes = .{
            .{ .name = "SecureContext" },
            .{ .name = "Exposed", .value = .{ .identifier_list = &.{ "Window", "Worker" } } },
        };

        /// Global contexts where this interface is exposed
        pub const exposed_in = .{
            .Window = true,
            .Worker = true,
        };

        /// Property binding hints for V8Interface (JS name, getter fn name, setter fn name or null) - ONLY own properties,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const properties = webidl.exposure.attributes("MLGraphBuilder", implemented, .{});

        /// Method binding hints for V8Interface (JS name, Zig function name, arity) - ONLY own instance methods,
        /// and only those implemented (GH #216: webidl.exposure)
        pub const methods = webidl.exposure.operations(implemented, .{
            .{ "input", "call_input", 2 },
            .{ "constant", "call_constant", 1 },
            .{ "build", "call_build", 1 },
            .{ "argMin", "call_argMin", 2 },
            .{ "argMax", "call_argMax", 2 },
            .{ "batchNormalization", "call_batchNormalization", 3 },
            .{ "cast", "call_cast", 2 },
            .{ "clamp", "call_clamp", 1 },
            .{ "concat", "call_concat", 2 },
            .{ "conv2d", "call_conv2d", 2 },
            .{ "convTranspose2d", "call_convTranspose2d", 2 },
            .{ "cumulativeSum", "call_cumulativeSum", 2 },
            .{ "add", "call_add", 2 },
            .{ "sub", "call_sub", 2 },
            .{ "mul", "call_mul", 2 },
            .{ "div", "call_div", 2 },
            .{ "max", "call_max", 2 },
            .{ "min", "call_min", 2 },
            .{ "pow", "call_pow", 2 },
            .{ "equal", "call_equal", 2 },
            .{ "notEqual", "call_notEqual", 2 },
            .{ "greater", "call_greater", 2 },
            .{ "greaterOrEqual", "call_greaterOrEqual", 2 },
            .{ "lesser", "call_lesser", 2 },
            .{ "lesserOrEqual", "call_lesserOrEqual", 2 },
            .{ "logicalNot", "call_logicalNot", 1 },
            .{ "logicalAnd", "call_logicalAnd", 2 },
            .{ "logicalOr", "call_logicalOr", 2 },
            .{ "logicalXor", "call_logicalXor", 2 },
            .{ "isNaN", "call_isNaN", 1 },
            .{ "isInfinite", "call_isInfinite", 1 },
            .{ "abs", "call_abs", 1 },
            .{ "ceil", "call_ceil", 1 },
            .{ "cos", "call_cos", 1 },
            .{ "erf", "call_erf", 1 },
            .{ "exp", "call_exp", 1 },
            .{ "floor", "call_floor", 1 },
            .{ "identity", "call_identity", 1 },
            .{ "log", "call_log", 1 },
            .{ "neg", "call_neg", 1 },
            .{ "reciprocal", "call_reciprocal", 1 },
            .{ "roundEven", "call_roundEven", 1 },
            .{ "sin", "call_sin", 1 },
            .{ "sign", "call_sign", 1 },
            .{ "sqrt", "call_sqrt", 1 },
            .{ "tan", "call_tan", 1 },
            .{ "dequantizeLinear", "call_dequantizeLinear", 3 },
            .{ "quantizeLinear", "call_quantizeLinear", 3 },
            .{ "elu", "call_elu", 1 },
            .{ "expand", "call_expand", 2 },
            .{ "gather", "call_gather", 2 },
            .{ "gatherElements", "call_gatherElements", 2 },
            .{ "gatherND", "call_gatherND", 2 },
            .{ "gelu", "call_gelu", 1 },
            .{ "gemm", "call_gemm", 2 },
            .{ "gru", "call_gru", 5 },
            .{ "gruCell", "call_gruCell", 5 },
            .{ "hardSigmoid", "call_hardSigmoid", 1 },
            .{ "hardSwish", "call_hardSwish", 1 },
            .{ "instanceNormalization", "call_instanceNormalization", 1 },
            .{ "layerNormalization", "call_layerNormalization", 1 },
            .{ "leakyRelu", "call_leakyRelu", 1 },
            .{ "linear", "call_linear", 1 },
            .{ "lstm", "call_lstm", 5 },
            .{ "lstmCell", "call_lstmCell", 6 },
            .{ "matmul", "call_matmul", 2 },
            .{ "pad", "call_pad", 3 },
            .{ "averagePool2d", "call_averagePool2d", 1 },
            .{ "l2Pool2d", "call_l2Pool2d", 1 },
            .{ "maxPool2d", "call_maxPool2d", 1 },
            .{ "prelu", "call_prelu", 2 },
            .{ "reduceL1", "call_reduceL1", 1 },
            .{ "reduceL2", "call_reduceL2", 1 },
            .{ "reduceLogSum", "call_reduceLogSum", 1 },
            .{ "reduceLogSumExp", "call_reduceLogSumExp", 1 },
            .{ "reduceMax", "call_reduceMax", 1 },
            .{ "reduceMean", "call_reduceMean", 1 },
            .{ "reduceMin", "call_reduceMin", 1 },
            .{ "reduceProduct", "call_reduceProduct", 1 },
            .{ "reduceSum", "call_reduceSum", 1 },
            .{ "reduceSumSquare", "call_reduceSumSquare", 1 },
            .{ "relu", "call_relu", 1 },
            .{ "resample2d", "call_resample2d", 1 },
            .{ "reshape", "call_reshape", 2 },
            .{ "reverse", "call_reverse", 1 },
            .{ "scatterElements", "call_scatterElements", 3 },
            .{ "scatterND", "call_scatterND", 3 },
            .{ "sigmoid", "call_sigmoid", 1 },
            .{ "slice", "call_slice", 3 },
            .{ "softmax", "call_softmax", 2 },
            .{ "softplus", "call_softplus", 1 },
            .{ "softsign", "call_softsign", 1 },
            .{ "split", "call_split", 2 },
            .{ "tanh", "call_tanh", 1 },
            .{ "tile", "call_tile", 2 },
            .{ "transpose", "call_transpose", 1 },
            .{ "triangular", "call_triangular", 1 },
            .{ "where", "call_where", 3 },
        });

        /// Methods defined/overridden by this interface
        pub const own_methods = .{
            "input",
            "constant",
            "build",
            "argMin",
            "argMax",
            "batchNormalization",
            "cast",
            "clamp",
            "concat",
            "conv2d",
            "convTranspose2d",
            "cumulativeSum",
            "add",
            "sub",
            "mul",
            "div",
            "max",
            "min",
            "pow",
            "equal",
            "notEqual",
            "greater",
            "greaterOrEqual",
            "lesser",
            "lesserOrEqual",
            "logicalNot",
            "logicalAnd",
            "logicalOr",
            "logicalXor",
            "isNaN",
            "isInfinite",
            "abs",
            "ceil",
            "cos",
            "erf",
            "exp",
            "floor",
            "identity",
            "log",
            "neg",
            "reciprocal",
            "roundEven",
            "sin",
            "sign",
            "sqrt",
            "tan",
            "dequantizeLinear",
            "quantizeLinear",
            "elu",
            "expand",
            "gather",
            "gatherElements",
            "gatherND",
            "gelu",
            "gemm",
            "gru",
            "gruCell",
            "hardSigmoid",
            "hardSwish",
            "instanceNormalization",
            "layerNormalization",
            "leakyRelu",
            "linear",
            "lstm",
            "lstmCell",
            "matmul",
            "pad",
            "averagePool2d",
            "l2Pool2d",
            "maxPool2d",
            "prelu",
            "reduceL1",
            "reduceL2",
            "reduceLogSum",
            "reduceLogSumExp",
            "reduceMax",
            "reduceMean",
            "reduceMin",
            "reduceProduct",
            "reduceSum",
            "reduceSumSquare",
            "relu",
            "resample2d",
            "reshape",
            "reverse",
            "scatterElements",
            "scatterND",
            "sigmoid",
            "slice",
            "softmax",
            "softplus",
            "softsign",
            "split",
            "tanh",
            "tile",
            "transpose",
            "triangular",
            "where",
        };

        /// Methods inherited from parent/mixins (rely on V8 prototype chain)
        pub const inherited_methods = .{};

        /// Properties to define eagerly (frequently accessed) - ONLY own properties
        pub const eager_properties = webidl.exposure.attributes("MLGraphBuilder", implemented, .{});

        /// Properties to define lazily (rarely accessed) - ONLY own properties
        pub const lazy_properties = webidl.exposure.attributes("MLGraphBuilder", implemented, .{});

        pub const has_constructor = implemented.call_constructor;
    };

    pub const State = runtime.FlattenedState(
        Meta.BaseType,
        Meta.MixinTypes,
        struct {
            _internal: ?*MLGraphBuilderImpl.InternalState = null,
        },
    );

    const delegates = .{
        .call_abs = if (implemented.call_abs) &call_abs else null,
        .call_add = if (implemented.call_add) &call_add else null,
        .call_argMax = if (implemented.call_argMax) &call_argMax else null,
        .call_argMin = if (implemented.call_argMin) &call_argMin else null,
        .call_averagePool2d = if (implemented.call_averagePool2d) &call_averagePool2d else null,
        .call_batchNormalization = if (implemented.call_batchNormalization) &call_batchNormalization else null,
        .call_build = if (implemented.call_build) &call_build else null,
        .call_cast = if (implemented.call_cast) &call_cast else null,
        .call_ceil = if (implemented.call_ceil) &call_ceil else null,
        .call_clamp = if (implemented.call_clamp) &call_clamp else null,
        .call_concat = if (implemented.call_concat) &call_concat else null,
        .call_constant = if (implemented.call_constant) &call_constant else null,
        .call_conv2d = if (implemented.call_conv2d) &call_conv2d else null,
        .call_convTranspose2d = if (implemented.call_convTranspose2d) &call_convTranspose2d else null,
        .call_cos = if (implemented.call_cos) &call_cos else null,
        .call_cumulativeSum = if (implemented.call_cumulativeSum) &call_cumulativeSum else null,
        .call_dequantizeLinear = if (implemented.call_dequantizeLinear) &call_dequantizeLinear else null,
        .call_div = if (implemented.call_div) &call_div else null,
        .call_elu = if (implemented.call_elu) &call_elu else null,
        .call_equal = if (implemented.call_equal) &call_equal else null,
        .call_erf = if (implemented.call_erf) &call_erf else null,
        .call_exp = if (implemented.call_exp) &call_exp else null,
        .call_expand = if (implemented.call_expand) &call_expand else null,
        .call_floor = if (implemented.call_floor) &call_floor else null,
        .call_gather = if (implemented.call_gather) &call_gather else null,
        .call_gatherElements = if (implemented.call_gatherElements) &call_gatherElements else null,
        .call_gatherND = if (implemented.call_gatherND) &call_gatherND else null,
        .call_gelu = if (implemented.call_gelu) &call_gelu else null,
        .call_gemm = if (implemented.call_gemm) &call_gemm else null,
        .call_greater = if (implemented.call_greater) &call_greater else null,
        .call_greaterOrEqual = if (implemented.call_greaterOrEqual) &call_greaterOrEqual else null,
        .call_gru = if (implemented.call_gru) &call_gru else null,
        .call_gruCell = if (implemented.call_gruCell) &call_gruCell else null,
        .call_hardSigmoid = if (implemented.call_hardSigmoid) &call_hardSigmoid else null,
        .call_hardSwish = if (implemented.call_hardSwish) &call_hardSwish else null,
        .call_identity = if (implemented.call_identity) &call_identity else null,
        .call_input = if (implemented.call_input) &call_input else null,
        .call_instanceNormalization = if (implemented.call_instanceNormalization) &call_instanceNormalization else null,
        .call_isInfinite = if (implemented.call_isInfinite) &call_isInfinite else null,
        .call_isNaN = if (implemented.call_isNaN) &call_isNaN else null,
        .call_l2Pool2d = if (implemented.call_l2Pool2d) &call_l2Pool2d else null,
        .call_layerNormalization = if (implemented.call_layerNormalization) &call_layerNormalization else null,
        .call_leakyRelu = if (implemented.call_leakyRelu) &call_leakyRelu else null,
        .call_lesser = if (implemented.call_lesser) &call_lesser else null,
        .call_lesserOrEqual = if (implemented.call_lesserOrEqual) &call_lesserOrEqual else null,
        .call_linear = if (implemented.call_linear) &call_linear else null,
        .call_log = if (implemented.call_log) &call_log else null,
        .call_logicalAnd = if (implemented.call_logicalAnd) &call_logicalAnd else null,
        .call_logicalNot = if (implemented.call_logicalNot) &call_logicalNot else null,
        .call_logicalOr = if (implemented.call_logicalOr) &call_logicalOr else null,
        .call_logicalXor = if (implemented.call_logicalXor) &call_logicalXor else null,
        .call_lstm = if (implemented.call_lstm) &call_lstm else null,
        .call_lstmCell = if (implemented.call_lstmCell) &call_lstmCell else null,
        .call_matmul = if (implemented.call_matmul) &call_matmul else null,
        .call_max = if (implemented.call_max) &call_max else null,
        .call_maxPool2d = if (implemented.call_maxPool2d) &call_maxPool2d else null,
        .call_min = if (implemented.call_min) &call_min else null,
        .call_mul = if (implemented.call_mul) &call_mul else null,
        .call_neg = if (implemented.call_neg) &call_neg else null,
        .call_notEqual = if (implemented.call_notEqual) &call_notEqual else null,
        .call_pad = if (implemented.call_pad) &call_pad else null,
        .call_pow = if (implemented.call_pow) &call_pow else null,
        .call_prelu = if (implemented.call_prelu) &call_prelu else null,
        .call_quantizeLinear = if (implemented.call_quantizeLinear) &call_quantizeLinear else null,
        .call_reciprocal = if (implemented.call_reciprocal) &call_reciprocal else null,
        .call_reduceL1 = if (implemented.call_reduceL1) &call_reduceL1 else null,
        .call_reduceL2 = if (implemented.call_reduceL2) &call_reduceL2 else null,
        .call_reduceLogSum = if (implemented.call_reduceLogSum) &call_reduceLogSum else null,
        .call_reduceLogSumExp = if (implemented.call_reduceLogSumExp) &call_reduceLogSumExp else null,
        .call_reduceMax = if (implemented.call_reduceMax) &call_reduceMax else null,
        .call_reduceMean = if (implemented.call_reduceMean) &call_reduceMean else null,
        .call_reduceMin = if (implemented.call_reduceMin) &call_reduceMin else null,
        .call_reduceProduct = if (implemented.call_reduceProduct) &call_reduceProduct else null,
        .call_reduceSum = if (implemented.call_reduceSum) &call_reduceSum else null,
        .call_reduceSumSquare = if (implemented.call_reduceSumSquare) &call_reduceSumSquare else null,
        .call_relu = if (implemented.call_relu) &call_relu else null,
        .call_resample2d = if (implemented.call_resample2d) &call_resample2d else null,
        .call_reshape = if (implemented.call_reshape) &call_reshape else null,
        .call_reverse = if (implemented.call_reverse) &call_reverse else null,
        .call_roundEven = if (implemented.call_roundEven) &call_roundEven else null,
        .call_scatterElements = if (implemented.call_scatterElements) &call_scatterElements else null,
        .call_scatterND = if (implemented.call_scatterND) &call_scatterND else null,
        .call_sigmoid = if (implemented.call_sigmoid) &call_sigmoid else null,
        .call_sign = if (implemented.call_sign) &call_sign else null,
        .call_sin = if (implemented.call_sin) &call_sin else null,
        .call_slice = if (implemented.call_slice) &call_slice else null,
        .call_softmax = if (implemented.call_softmax) &call_softmax else null,
        .call_softplus = if (implemented.call_softplus) &call_softplus else null,
        .call_softsign = if (implemented.call_softsign) &call_softsign else null,
        .call_split = if (implemented.call_split) &call_split else null,
        .call_sqrt = if (implemented.call_sqrt) &call_sqrt else null,
        .call_sub = if (implemented.call_sub) &call_sub else null,
        .call_tan = if (implemented.call_tan) &call_tan else null,
        .call_tanh = if (implemented.call_tanh) &call_tanh else null,
        .call_tile = if (implemented.call_tile) &call_tile else null,
        .call_transpose = if (implemented.call_transpose) &call_transpose else null,
        .call_triangular = if (implemented.call_triangular) &call_triangular else null,
        .call_where = if (implemented.call_where) &call_where else null,

        .deinit = &deinit,
    };
    pub const vtable = runtime.buildVTable(&delegates, Meta.name, State);

    /// Make a new instance: the construction chain, this interface's State
    /// and vtable.
    pub fn init(allocator: std.mem.Allocator, ctx: runtime.Context) !*runtime.Instance {
        return initChain(allocator, State, &vtable, ctx, .{});
    }

    /// Make a new instance with construction arguments: facts given at
    /// construction, as a C++ constructor's parameters. Each field of `args`
    /// must be taken by an impl on the chain (its `construction_args`).
    pub fn initWith(allocator: std.mem.Allocator, ctx: runtime.Context, args: anytype) !*runtime.Instance {
        inline for (@typeInfo(@TypeOf(args)).@"struct".field_names) |field_name| {
            if (comptime !takesConstructionArg(field_name)) @compileError("MLGraphBuilder has no construction argument '" ++ field_name ++ "'");
        }
        return initChain(allocator, State, &vtable, ctx, args);
    }

    /// The construction chain for a descendant's State and vtable, for an
    /// impl that still chains by hand.
    pub fn initWithState(
        allocator: std.mem.Allocator,
        comptime StateType: type,
        vtable_ptr: *const runtime.VTable,
        ctx: runtime.Context,
    ) !*runtime.Instance {
        return initChain(allocator, StateType, vtable_ptr, ctx, .{});
    }

    /// The construction chain: the parent interface's, then the impl's own
    /// steps (`initOwn`), whose failure unwinds the parent's part and frees
    /// the slot. An impl that still defines `init` chains by hand.
    pub inline fn initChain(
        allocator: std.mem.Allocator,
        comptime StateType: type,
        vtable_ptr: *const runtime.VTable,
        ctx: runtime.Context,
        args: anytype,
    ) !*runtime.Instance {
        if (comptime @hasDecl(MLGraphBuilderImpl, "init") and @hasDecl(MLGraphBuilderImpl, "initOwn")) @compileError("MLGraphBuilderImpl defines both init and initOwn");
        if (comptime @hasDecl(MLGraphBuilderImpl, "init")) return MLGraphBuilderImpl.init(allocator, StateType, vtable_ptr, ctx);
        const instance = try runtime.Instance.init(allocator, StateType, vtable_ptr, ctx);
        if (comptime @hasDecl(MLGraphBuilderImpl, "initOwn")) {
            errdefer {
                runtime.gc.releaseStorage(instance);
            }
            try MLGraphBuilderImpl.initOwn(instance, allocator, StateType, args);
        }
        return instance;
    }

    /// Whether an impl on the construction chain takes the construction
    /// argument `name`. A level that chains by hand passes nothing on.
    pub fn takesConstructionArg(comptime name: []const u8) bool {
        if (comptime @hasDecl(MLGraphBuilderImpl, "init")) return false;
        if (comptime @hasDecl(MLGraphBuilderImpl, "construction_args")) {
            inline for (MLGraphBuilderImpl.construction_args) |arg| {
                if (comptime std.mem.eql(u8, arg, name)) return true;
            }
        }
        return false;
    }

    /// The vtable's destructor: the destruction chain.
    pub fn deinit(instance: *runtime.Instance) void {
        deinitChain(instance);
    }

    /// The destruction chain: the impl's own part (`deinitOwn`), then the
    /// parent interface's - construction in reverse. An impl that still
    /// defines `deinit` chains by hand.
    pub inline fn deinitChain(instance: *runtime.Instance) void {
        if (comptime @hasDecl(MLGraphBuilderImpl, "deinit") and @hasDecl(MLGraphBuilderImpl, "deinitOwn")) @compileError("MLGraphBuilderImpl defines both deinit and deinitOwn");
        if (comptime @hasDecl(MLGraphBuilderImpl, "deinit")) return MLGraphBuilderImpl.deinit(instance);
        if (comptime @hasDecl(MLGraphBuilderImpl, "deinitOwn")) MLGraphBuilderImpl.deinitOwn(instance);
    }

    /// The impl's process-wide hooks, installed once at process start
    /// (crane.Process, through the root's process_hooks).
    pub fn installHooks() void {
        const impls = @import("impls");
        if (comptime @hasDecl(impls, "MLGraphBuilder")) {
            if (comptime @hasDecl(impls.MLGraphBuilder, "installHooks")) impls.MLGraphBuilder.installHooks();
        }
    }

    pub const constructor_required_arguments: usize = 1;

    /// WebIDL constructor
    /// Note: Uses ctx.allocator internally for all allocations to ensure
    /// consistency with deinit which uses instance.ctx.allocator
    pub fn call_constructor(ctx: runtime.Context, context: *runtime.Instance) !*runtime.Instance {
        if (comptime !implemented.call_constructor) @compileError("MLGraphBuilderImpl declares no call_constructor: MLGraphBuilder's constructor is not implemented");
        if (comptime @FieldType(std.meta.ArgsTuple(@TypeOf(MLGraphBuilderImpl.call_constructor)), "0") == *runtime.Instance) {
            // WebIDL 3.7.1 step 1.8: internally create a new object implementing
            // the interface. Until it is returned, the construction is its only
            // owner: a failed step frees it whole.
            const instance = try init(ctx.allocator, ctx);
            errdefer runtime.gc.releaseFailedConstruction(instance);
            // Step 1.9: perform the constructor steps with object as this.
            try MLGraphBuilderImpl.call_constructor(instance, context);
            return instance;
        } else {
            // A factory: the impl makes the object, and frees it whole when a
            // step fails (tools/lint_constructors.zig).
            return try MLGraphBuilderImpl.call_constructor(ctx, context);
        }
    }

    /// WebIDL interface types: the interface each interface-typed constructor
    /// argument converts to (ConstructorArgs variant - "" for a sole
    /// constructor -, argument index, interface).
    pub const constructor_interface_arguments = .{
        .{ "", 0, "MLContext" },
    };

    pub fn call_sin(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_sin) @compileError("MLGraphBuilderImpl declares no call_sin: MLGraphBuilder.sin is not implemented");

        return try MLGraphBuilderImpl.call_sin(instance, input, options);
    }

    pub fn call_lesser(instance: *runtime.Instance, a: *runtime.Instance, b: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_lesser) @compileError("MLGraphBuilderImpl declares no call_lesser: MLGraphBuilder.lesser is not implemented");

        return try MLGraphBuilderImpl.call_lesser(instance, a, b, options);
    }

    pub fn call_isNaN(instance: *runtime.Instance, a: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_isNaN) @compileError("MLGraphBuilderImpl declares no call_isNaN: MLGraphBuilder.isNaN is not implemented");

        return try MLGraphBuilderImpl.call_isNaN(instance, a, options);
    }

    pub fn call_notEqual(instance: *runtime.Instance, a: *runtime.Instance, b: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_notEqual) @compileError("MLGraphBuilderImpl declares no call_notEqual: MLGraphBuilder.notEqual is not implemented");

        return try MLGraphBuilderImpl.call_notEqual(instance, a, b, options);
    }

    pub fn call_roundEven(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_roundEven) @compileError("MLGraphBuilderImpl declares no call_roundEven: MLGraphBuilder.roundEven is not implemented");

        return try MLGraphBuilderImpl.call_roundEven(instance, input, options);
    }

    pub fn call_sign(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_sign) @compileError("MLGraphBuilderImpl declares no call_sign: MLGraphBuilder.sign is not implemented");

        return try MLGraphBuilderImpl.call_sign(instance, input, options);
    }

    pub fn call_gru(instance: *runtime.Instance, input: *runtime.Instance, weight: *runtime.Instance, recurrentWeight: *runtime.Instance, steps: u32, hiddenSize: u32, options: webidl.Opt(MLGruOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_gru) @compileError("MLGraphBuilderImpl declares no call_gru: MLGraphBuilder.gru is not implemented");

        return try MLGraphBuilderImpl.call_gru(instance, input, weight, recurrentWeight, steps, hiddenSize, options);
    }

    pub fn call_averagePool2d(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLPool2dOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_averagePool2d) @compileError("MLGraphBuilderImpl declares no call_averagePool2d: MLGraphBuilder.averagePool2d is not implemented");

        return try MLGraphBuilderImpl.call_averagePool2d(instance, input, options);
    }

    pub fn call_scatterND(instance: *runtime.Instance, input: *runtime.Instance, indices: *runtime.Instance, updates: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_scatterND) @compileError("MLGraphBuilderImpl declares no call_scatterND: MLGraphBuilder.scatterND is not implemented");

        return try MLGraphBuilderImpl.call_scatterND(instance, input, indices, updates, options);
    }

    pub fn call_sigmoid(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_sigmoid) @compileError("MLGraphBuilderImpl declares no call_sigmoid: MLGraphBuilder.sigmoid is not implemented");

        return try MLGraphBuilderImpl.call_sigmoid(instance, input, options);
    }

    pub fn call_softsign(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_softsign) @compileError("MLGraphBuilderImpl declares no call_softsign: MLGraphBuilder.softsign is not implemented");

        return try MLGraphBuilderImpl.call_softsign(instance, input, options);
    }

    pub fn call_reduceSumSquare(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLReduceOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_reduceSumSquare) @compileError("MLGraphBuilderImpl declares no call_reduceSumSquare: MLGraphBuilder.reduceSumSquare is not implemented");

        return try MLGraphBuilderImpl.call_reduceSumSquare(instance, input, options);
    }

    pub fn call_linear(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLLinearOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_linear) @compileError("MLGraphBuilderImpl declares no call_linear: MLGraphBuilder.linear is not implemented");

        return try MLGraphBuilderImpl.call_linear(instance, input, options);
    }

    pub fn call_reduceLogSum(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLReduceOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_reduceLogSum) @compileError("MLGraphBuilderImpl declares no call_reduceLogSum: MLGraphBuilder.reduceLogSum is not implemented");

        return try MLGraphBuilderImpl.call_reduceLogSum(instance, input, options);
    }

    pub fn call_argMin(instance: *runtime.Instance, input: *runtime.Instance, axis: u32, options: webidl.Opt(MLArgMinMaxOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_argMin) @compileError("MLGraphBuilderImpl declares no call_argMin: MLGraphBuilder.argMin is not implemented");

        return try MLGraphBuilderImpl.call_argMin(instance, input, axis, options);
    }

    pub fn call_batchNormalization(instance: *runtime.Instance, input: *runtime.Instance, mean: *runtime.Instance, variance: *runtime.Instance, options: webidl.Opt(MLBatchNormalizationOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_batchNormalization) @compileError("MLGraphBuilderImpl declares no call_batchNormalization: MLGraphBuilder.batchNormalization is not implemented");

        return try MLGraphBuilderImpl.call_batchNormalization(instance, input, mean, variance, options);
    }

    pub fn call_cumulativeSum(instance: *runtime.Instance, input: *runtime.Instance, axis: u32, options: webidl.Opt(MLCumulativeSumOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_cumulativeSum) @compileError("MLGraphBuilderImpl declares no call_cumulativeSum: MLGraphBuilder.cumulativeSum is not implemented");

        return try MLGraphBuilderImpl.call_cumulativeSum(instance, input, axis, options);
    }

    pub fn call_abs(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_abs) @compileError("MLGraphBuilderImpl declares no call_abs: MLGraphBuilder.abs is not implemented");

        return try MLGraphBuilderImpl.call_abs(instance, input, options);
    }

    pub fn call_cos(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_cos) @compileError("MLGraphBuilderImpl declares no call_cos: MLGraphBuilder.cos is not implemented");

        return try MLGraphBuilderImpl.call_cos(instance, input, options);
    }

    pub fn call_gemm(instance: *runtime.Instance, a: *runtime.Instance, b: *runtime.Instance, options: webidl.Opt(MLGemmOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_gemm) @compileError("MLGraphBuilderImpl declares no call_gemm: MLGraphBuilder.gemm is not implemented");

        return try MLGraphBuilderImpl.call_gemm(instance, a, b, options);
    }

    pub fn call_reduceL2(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLReduceOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_reduceL2) @compileError("MLGraphBuilderImpl declares no call_reduceL2: MLGraphBuilder.reduceL2 is not implemented");

        return try MLGraphBuilderImpl.call_reduceL2(instance, input, options);
    }

    pub fn call_softmax(instance: *runtime.Instance, input: *runtime.Instance, axis: u32, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_softmax) @compileError("MLGraphBuilderImpl declares no call_softmax: MLGraphBuilder.softmax is not implemented");

        return try MLGraphBuilderImpl.call_softmax(instance, input, axis, options);
    }

    pub fn call_min(instance: *runtime.Instance, a: *runtime.Instance, b: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_min) @compileError("MLGraphBuilderImpl declares no call_min: MLGraphBuilder.min is not implemented");

        return try MLGraphBuilderImpl.call_min(instance, a, b, options);
    }

    pub fn call_elu(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLEluOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_elu) @compileError("MLGraphBuilderImpl declares no call_elu: MLGraphBuilder.elu is not implemented");

        return try MLGraphBuilderImpl.call_elu(instance, input, options);
    }

    pub fn call_logicalOr(instance: *runtime.Instance, a: *runtime.Instance, b: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_logicalOr) @compileError("MLGraphBuilderImpl declares no call_logicalOr: MLGraphBuilder.logicalOr is not implemented");

        return try MLGraphBuilderImpl.call_logicalOr(instance, a, b, options);
    }

    pub fn call_gatherElements(instance: *runtime.Instance, input: *runtime.Instance, indices: *runtime.Instance, options: webidl.Opt(MLGatherOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_gatherElements) @compileError("MLGraphBuilderImpl declares no call_gatherElements: MLGraphBuilder.gatherElements is not implemented");

        return try MLGraphBuilderImpl.call_gatherElements(instance, input, indices, options);
    }

    pub fn call_clamp(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLClampOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_clamp) @compileError("MLGraphBuilderImpl declares no call_clamp: MLGraphBuilder.clamp is not implemented");

        return try MLGraphBuilderImpl.call_clamp(instance, input, options);
    }

    pub fn call_sqrt(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_sqrt) @compileError("MLGraphBuilderImpl declares no call_sqrt: MLGraphBuilder.sqrt is not implemented");

        return try MLGraphBuilderImpl.call_sqrt(instance, input, options);
    }

    pub fn call_relu(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_relu) @compileError("MLGraphBuilderImpl declares no call_relu: MLGraphBuilder.relu is not implemented");

        return try MLGraphBuilderImpl.call_relu(instance, input, options);
    }

    pub fn call_split(instance: *runtime.Instance, input: *runtime.Instance, splits: UnsignedLongOrSequenceOfUnsignedLong, options: webidl.Opt(MLSplitOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_split) @compileError("MLGraphBuilderImpl declares no call_split: MLGraphBuilder.split is not implemented");

        return try MLGraphBuilderImpl.call_split(instance, input, splits, options);
    }

    pub fn call_expand(instance: *runtime.Instance, input: *runtime.Instance, newShape: []const u32, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_expand) @compileError("MLGraphBuilderImpl declares no call_expand: MLGraphBuilder.expand is not implemented");

        return try MLGraphBuilderImpl.call_expand(instance, input, newShape, options);
    }

    pub fn call_floor(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_floor) @compileError("MLGraphBuilderImpl declares no call_floor: MLGraphBuilder.floor is not implemented");

        return try MLGraphBuilderImpl.call_floor(instance, input, options);
    }

    pub fn call_gelu(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_gelu) @compileError("MLGraphBuilderImpl declares no call_gelu: MLGraphBuilder.gelu is not implemented");

        return try MLGraphBuilderImpl.call_gelu(instance, input, options);
    }

    pub fn call_matmul(instance: *runtime.Instance, a: *runtime.Instance, b: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_matmul) @compileError("MLGraphBuilderImpl declares no call_matmul: MLGraphBuilder.matmul is not implemented");

        return try MLGraphBuilderImpl.call_matmul(instance, a, b, options);
    }

    pub fn call_reduceL1(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLReduceOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_reduceL1) @compileError("MLGraphBuilderImpl declares no call_reduceL1: MLGraphBuilder.reduceL1 is not implemented");

        return try MLGraphBuilderImpl.call_reduceL1(instance, input, options);
    }

    pub fn call_cast(instance: *runtime.Instance, input: *runtime.Instance, dataType: MLOperandDataType, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_cast) @compileError("MLGraphBuilderImpl declares no call_cast: MLGraphBuilder.cast is not implemented");

        return try MLGraphBuilderImpl.call_cast(instance, input, dataType, options);
    }

    pub fn call_reduceSum(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLReduceOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_reduceSum) @compileError("MLGraphBuilderImpl declares no call_reduceSum: MLGraphBuilder.reduceSum is not implemented");

        return try MLGraphBuilderImpl.call_reduceSum(instance, input, options);
    }

    pub fn call_reshape(instance: *runtime.Instance, input: *runtime.Instance, newShape: []const u32, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_reshape) @compileError("MLGraphBuilderImpl declares no call_reshape: MLGraphBuilder.reshape is not implemented");

        return try MLGraphBuilderImpl.call_reshape(instance, input, newShape, options);
    }

    pub fn call_slice(instance: *runtime.Instance, input: *runtime.Instance, starts: []const u32, sizes: []const u32, options: webidl.Opt(MLSliceOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_slice) @compileError("MLGraphBuilderImpl declares no call_slice: MLGraphBuilder.slice is not implemented");

        return try MLGraphBuilderImpl.call_slice(instance, input, starts, sizes, options);
    }

    pub fn call_convTranspose2d(instance: *runtime.Instance, input: *runtime.Instance, filter: *runtime.Instance, options: webidl.Opt(MLConvTranspose2dOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_convTranspose2d) @compileError("MLGraphBuilderImpl declares no call_convTranspose2d: MLGraphBuilder.convTranspose2d is not implemented");

        return try MLGraphBuilderImpl.call_convTranspose2d(instance, input, filter, options);
    }

    pub fn call_max(instance: *runtime.Instance, a: *runtime.Instance, b: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_max) @compileError("MLGraphBuilderImpl declares no call_max: MLGraphBuilder.max is not implemented");

        return try MLGraphBuilderImpl.call_max(instance, a, b, options);
    }

    pub fn call_logicalAnd(instance: *runtime.Instance, a: *runtime.Instance, b: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_logicalAnd) @compileError("MLGraphBuilderImpl declares no call_logicalAnd: MLGraphBuilder.logicalAnd is not implemented");

        return try MLGraphBuilderImpl.call_logicalAnd(instance, a, b, options);
    }

    pub fn call_add(instance: *runtime.Instance, a: *runtime.Instance, b: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_add) @compileError("MLGraphBuilderImpl declares no call_add: MLGraphBuilder.add is not implemented");

        return try MLGraphBuilderImpl.call_add(instance, a, b, options);
    }

    pub fn call_quantizeLinear(instance: *runtime.Instance, input: *runtime.Instance, scale: *runtime.Instance, zeroPoint: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_quantizeLinear) @compileError("MLGraphBuilderImpl declares no call_quantizeLinear: MLGraphBuilder.quantizeLinear is not implemented");

        return try MLGraphBuilderImpl.call_quantizeLinear(instance, input, scale, zeroPoint, options);
    }

    pub fn call_sub(instance: *runtime.Instance, a: *runtime.Instance, b: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_sub) @compileError("MLGraphBuilderImpl declares no call_sub: MLGraphBuilder.sub is not implemented");

        return try MLGraphBuilderImpl.call_sub(instance, a, b, options);
    }

    pub fn call_erf(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_erf) @compileError("MLGraphBuilderImpl declares no call_erf: MLGraphBuilder.erf is not implemented");

        return try MLGraphBuilderImpl.call_erf(instance, input, options);
    }

    pub fn call_neg(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_neg) @compileError("MLGraphBuilderImpl declares no call_neg: MLGraphBuilder.neg is not implemented");

        return try MLGraphBuilderImpl.call_neg(instance, input, options);
    }

    pub fn call_ceil(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_ceil) @compileError("MLGraphBuilderImpl declares no call_ceil: MLGraphBuilder.ceil is not implemented");

        return try MLGraphBuilderImpl.call_ceil(instance, input, options);
    }

    pub fn call_tile(instance: *runtime.Instance, input: *runtime.Instance, repetitions: []const u32, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_tile) @compileError("MLGraphBuilderImpl declares no call_tile: MLGraphBuilder.tile is not implemented");

        return try MLGraphBuilderImpl.call_tile(instance, input, repetitions, options);
    }

    pub fn call_gatherND(instance: *runtime.Instance, input: *runtime.Instance, indices: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_gatherND) @compileError("MLGraphBuilderImpl declares no call_gatherND: MLGraphBuilder.gatherND is not implemented");

        return try MLGraphBuilderImpl.call_gatherND(instance, input, indices, options);
    }

    pub fn call_leakyRelu(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLLeakyReluOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_leakyRelu) @compileError("MLGraphBuilderImpl declares no call_leakyRelu: MLGraphBuilder.leakyRelu is not implemented");

        return try MLGraphBuilderImpl.call_leakyRelu(instance, input, options);
    }

    pub fn call_gather(instance: *runtime.Instance, input: *runtime.Instance, indices: *runtime.Instance, options: webidl.Opt(MLGatherOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_gather) @compileError("MLGraphBuilderImpl declares no call_gather: MLGraphBuilder.gather is not implemented");

        return try MLGraphBuilderImpl.call_gather(instance, input, indices, options);
    }

    pub fn call_reduceMin(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLReduceOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_reduceMin) @compileError("MLGraphBuilderImpl declares no call_reduceMin: MLGraphBuilder.reduceMin is not implemented");

        return try MLGraphBuilderImpl.call_reduceMin(instance, input, options);
    }

    pub fn call_lstmCell(instance: *runtime.Instance, input: *runtime.Instance, weight: *runtime.Instance, recurrentWeight: *runtime.Instance, hiddenState: *runtime.Instance, cellState: *runtime.Instance, hiddenSize: u32, options: webidl.Opt(MLLstmCellOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_lstmCell) @compileError("MLGraphBuilderImpl declares no call_lstmCell: MLGraphBuilder.lstmCell is not implemented");

        return try MLGraphBuilderImpl.call_lstmCell(instance, input, weight, recurrentWeight, hiddenState, cellState, hiddenSize, options);
    }

    pub fn call_lstm(instance: *runtime.Instance, input: *runtime.Instance, weight: *runtime.Instance, recurrentWeight: *runtime.Instance, steps: u32, hiddenSize: u32, options: webidl.Opt(MLLstmOptions)) anyerror!runtime.JSValue {
        if (comptime !implemented.call_lstm) @compileError("MLGraphBuilderImpl declares no call_lstm: MLGraphBuilder.lstm is not implemented");

        return try MLGraphBuilderImpl.call_lstm(instance, input, weight, recurrentWeight, steps, hiddenSize, options);
    }

    pub fn call_lesserOrEqual(instance: *runtime.Instance, a: *runtime.Instance, b: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_lesserOrEqual) @compileError("MLGraphBuilderImpl declares no call_lesserOrEqual: MLGraphBuilder.lesserOrEqual is not implemented");

        return try MLGraphBuilderImpl.call_lesserOrEqual(instance, a, b, options);
    }

    pub fn call_reverse(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLReverseOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_reverse) @compileError("MLGraphBuilderImpl declares no call_reverse: MLGraphBuilder.reverse is not implemented");

        return try MLGraphBuilderImpl.call_reverse(instance, input, options);
    }

    pub fn call_isInfinite(instance: *runtime.Instance, a: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_isInfinite) @compileError("MLGraphBuilderImpl declares no call_isInfinite: MLGraphBuilder.isInfinite is not implemented");

        return try MLGraphBuilderImpl.call_isInfinite(instance, a, options);
    }

    pub fn call_input(instance: *runtime.Instance, name: runtime.USVString, descriptor: MLOperandDescriptor) anyerror!*runtime.Instance {
        if (comptime !implemented.call_input) @compileError("MLGraphBuilderImpl declares no call_input: MLGraphBuilder.input is not implemented");

        return try MLGraphBuilderImpl.call_input(instance, name, descriptor);
    }

    pub fn call_equal(instance: *runtime.Instance, a: *runtime.Instance, b: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_equal) @compileError("MLGraphBuilderImpl declares no call_equal: MLGraphBuilder.equal is not implemented");

        return try MLGraphBuilderImpl.call_equal(instance, a, b, options);
    }

    pub fn call_reduceLogSumExp(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLReduceOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_reduceLogSumExp) @compileError("MLGraphBuilderImpl declares no call_reduceLogSumExp: MLGraphBuilder.reduceLogSumExp is not implemented");

        return try MLGraphBuilderImpl.call_reduceLogSumExp(instance, input, options);
    }

    pub fn call_exp(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_exp) @compileError("MLGraphBuilderImpl declares no call_exp: MLGraphBuilder.exp is not implemented");

        return try MLGraphBuilderImpl.call_exp(instance, input, options);
    }

    pub fn call_layerNormalization(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLLayerNormalizationOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_layerNormalization) @compileError("MLGraphBuilderImpl declares no call_layerNormalization: MLGraphBuilder.layerNormalization is not implemented");

        return try MLGraphBuilderImpl.call_layerNormalization(instance, input, options);
    }

    pub fn call_logicalXor(instance: *runtime.Instance, a: *runtime.Instance, b: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_logicalXor) @compileError("MLGraphBuilderImpl declares no call_logicalXor: MLGraphBuilder.logicalXor is not implemented");

        return try MLGraphBuilderImpl.call_logicalXor(instance, a, b, options);
    }

    pub fn call_hardSigmoid(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLHardSigmoidOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_hardSigmoid) @compileError("MLGraphBuilderImpl declares no call_hardSigmoid: MLGraphBuilder.hardSigmoid is not implemented");

        return try MLGraphBuilderImpl.call_hardSigmoid(instance, input, options);
    }

    pub fn call_hardSwish(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_hardSwish) @compileError("MLGraphBuilderImpl declares no call_hardSwish: MLGraphBuilder.hardSwish is not implemented");

        return try MLGraphBuilderImpl.call_hardSwish(instance, input, options);
    }

    pub fn call_reciprocal(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_reciprocal) @compileError("MLGraphBuilderImpl declares no call_reciprocal: MLGraphBuilder.reciprocal is not implemented");

        return try MLGraphBuilderImpl.call_reciprocal(instance, input, options);
    }

    pub fn call_gruCell(instance: *runtime.Instance, input: *runtime.Instance, weight: *runtime.Instance, recurrentWeight: *runtime.Instance, hiddenState: *runtime.Instance, hiddenSize: u32, options: webidl.Opt(MLGruCellOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_gruCell) @compileError("MLGraphBuilderImpl declares no call_gruCell: MLGraphBuilder.gruCell is not implemented");

        return try MLGraphBuilderImpl.call_gruCell(instance, input, weight, recurrentWeight, hiddenState, hiddenSize, options);
    }

    pub fn call_logicalNot(instance: *runtime.Instance, a: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_logicalNot) @compileError("MLGraphBuilderImpl declares no call_logicalNot: MLGraphBuilder.logicalNot is not implemented");

        return try MLGraphBuilderImpl.call_logicalNot(instance, a, options);
    }

    pub fn call_tan(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_tan) @compileError("MLGraphBuilderImpl declares no call_tan: MLGraphBuilder.tan is not implemented");

        return try MLGraphBuilderImpl.call_tan(instance, input, options);
    }

    pub fn call_maxPool2d(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLPool2dOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_maxPool2d) @compileError("MLGraphBuilderImpl declares no call_maxPool2d: MLGraphBuilder.maxPool2d is not implemented");

        return try MLGraphBuilderImpl.call_maxPool2d(instance, input, options);
    }

    pub fn call_triangular(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLTriangularOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_triangular) @compileError("MLGraphBuilderImpl declares no call_triangular: MLGraphBuilder.triangular is not implemented");

        return try MLGraphBuilderImpl.call_triangular(instance, input, options);
    }

    pub fn call_identity(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_identity) @compileError("MLGraphBuilderImpl declares no call_identity: MLGraphBuilder.identity is not implemented");

        return try MLGraphBuilderImpl.call_identity(instance, input, options);
    }

    pub fn call_log(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_log) @compileError("MLGraphBuilderImpl declares no call_log: MLGraphBuilder.log is not implemented");

        return try MLGraphBuilderImpl.call_log(instance, input, options);
    }

    pub fn call_transpose(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLTransposeOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_transpose) @compileError("MLGraphBuilderImpl declares no call_transpose: MLGraphBuilder.transpose is not implemented");

        return try MLGraphBuilderImpl.call_transpose(instance, input, options);
    }

    pub fn call_dequantizeLinear(instance: *runtime.Instance, input: *runtime.Instance, scale: *runtime.Instance, zeroPoint: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_dequantizeLinear) @compileError("MLGraphBuilderImpl declares no call_dequantizeLinear: MLGraphBuilder.dequantizeLinear is not implemented");

        return try MLGraphBuilderImpl.call_dequantizeLinear(instance, input, scale, zeroPoint, options);
    }

    pub fn call_concat(instance: *runtime.Instance, inputs: []const *runtime.Instance, axis: u32, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_concat) @compileError("MLGraphBuilderImpl declares no call_concat: MLGraphBuilder.concat is not implemented");

        return try MLGraphBuilderImpl.call_concat(instance, inputs, axis, options);
    }

    pub fn call_conv2d(instance: *runtime.Instance, input: *runtime.Instance, filter: *runtime.Instance, options: webidl.Opt(MLConv2dOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_conv2d) @compileError("MLGraphBuilderImpl declares no call_conv2d: MLGraphBuilder.conv2d is not implemented");

        return try MLGraphBuilderImpl.call_conv2d(instance, input, filter, options);
    }

    pub fn call_pow(instance: *runtime.Instance, a: *runtime.Instance, b: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_pow) @compileError("MLGraphBuilderImpl declares no call_pow: MLGraphBuilder.pow is not implemented");

        return try MLGraphBuilderImpl.call_pow(instance, a, b, options);
    }

    pub fn call_l2Pool2d(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLPool2dOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_l2Pool2d) @compileError("MLGraphBuilderImpl declares no call_l2Pool2d: MLGraphBuilder.l2Pool2d is not implemented");

        return try MLGraphBuilderImpl.call_l2Pool2d(instance, input, options);
    }

    pub fn call_mul(instance: *runtime.Instance, a: *runtime.Instance, b: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_mul) @compileError("MLGraphBuilderImpl declares no call_mul: MLGraphBuilder.mul is not implemented");

        return try MLGraphBuilderImpl.call_mul(instance, a, b, options);
    }

    pub fn call_argMax(instance: *runtime.Instance, input: *runtime.Instance, axis: u32, options: webidl.Opt(MLArgMinMaxOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_argMax) @compileError("MLGraphBuilderImpl declares no call_argMax: MLGraphBuilder.argMax is not implemented");

        return try MLGraphBuilderImpl.call_argMax(instance, input, axis, options);
    }

    pub fn call_div(instance: *runtime.Instance, a: *runtime.Instance, b: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_div) @compileError("MLGraphBuilderImpl declares no call_div: MLGraphBuilder.div is not implemented");

        return try MLGraphBuilderImpl.call_div(instance, a, b, options);
    }

    pub fn call_greater(instance: *runtime.Instance, a: *runtime.Instance, b: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_greater) @compileError("MLGraphBuilderImpl declares no call_greater: MLGraphBuilder.greater is not implemented");

        return try MLGraphBuilderImpl.call_greater(instance, a, b, options);
    }

    pub fn call_reduceMax(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLReduceOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_reduceMax) @compileError("MLGraphBuilderImpl declares no call_reduceMax: MLGraphBuilder.reduceMax is not implemented");

        return try MLGraphBuilderImpl.call_reduceMax(instance, input, options);
    }

    pub fn call_reduceMean(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLReduceOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_reduceMean) @compileError("MLGraphBuilderImpl declares no call_reduceMean: MLGraphBuilder.reduceMean is not implemented");

        return try MLGraphBuilderImpl.call_reduceMean(instance, input, options);
    }

    pub fn call_constant(instance: *runtime.Instance, descriptor: MLOperandDescriptor, buffer: AllowSharedBufferSource) anyerror!*runtime.Instance {
        if (comptime !implemented.call_constant) @compileError("MLGraphBuilderImpl declares no call_constant: MLGraphBuilder.constant is not implemented");

        return try MLGraphBuilderImpl.call_constant(instance, descriptor, buffer);
    }

    pub fn call_greaterOrEqual(instance: *runtime.Instance, a: *runtime.Instance, b: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_greaterOrEqual) @compileError("MLGraphBuilderImpl declares no call_greaterOrEqual: MLGraphBuilder.greaterOrEqual is not implemented");

        return try MLGraphBuilderImpl.call_greaterOrEqual(instance, a, b, options);
    }

    pub fn call_reduceProduct(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLReduceOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_reduceProduct) @compileError("MLGraphBuilderImpl declares no call_reduceProduct: MLGraphBuilder.reduceProduct is not implemented");

        return try MLGraphBuilderImpl.call_reduceProduct(instance, input, options);
    }

    pub fn call_resample2d(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLResample2dOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_resample2d) @compileError("MLGraphBuilderImpl declares no call_resample2d: MLGraphBuilder.resample2d is not implemented");

        return try MLGraphBuilderImpl.call_resample2d(instance, input, options);
    }

    pub fn call_pad(instance: *runtime.Instance, input: *runtime.Instance, beginningPadding: []const u32, endingPadding: []const u32, options: webidl.Opt(MLPadOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_pad) @compileError("MLGraphBuilderImpl declares no call_pad: MLGraphBuilder.pad is not implemented");

        return try MLGraphBuilderImpl.call_pad(instance, input, beginningPadding, endingPadding, options);
    }

    pub fn call_scatterElements(instance: *runtime.Instance, input: *runtime.Instance, indices: *runtime.Instance, updates: *runtime.Instance, options: webidl.Opt(MLScatterOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_scatterElements) @compileError("MLGraphBuilderImpl declares no call_scatterElements: MLGraphBuilder.scatterElements is not implemented");

        return try MLGraphBuilderImpl.call_scatterElements(instance, input, indices, updates, options);
    }

    pub fn call_instanceNormalization(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLInstanceNormalizationOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_instanceNormalization) @compileError("MLGraphBuilderImpl declares no call_instanceNormalization: MLGraphBuilder.instanceNormalization is not implemented");

        return try MLGraphBuilderImpl.call_instanceNormalization(instance, input, options);
    }

    pub fn call_softplus(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_softplus) @compileError("MLGraphBuilderImpl declares no call_softplus: MLGraphBuilder.softplus is not implemented");

        return try MLGraphBuilderImpl.call_softplus(instance, input, options);
    }

    pub fn call_tanh(instance: *runtime.Instance, input: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_tanh) @compileError("MLGraphBuilderImpl declares no call_tanh: MLGraphBuilder.tanh is not implemented");

        return try MLGraphBuilderImpl.call_tanh(instance, input, options);
    }

    pub fn call_where(instance: *runtime.Instance, condition: *runtime.Instance, trueValue: *runtime.Instance, falseValue: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_where) @compileError("MLGraphBuilderImpl declares no call_where: MLGraphBuilder.where is not implemented");

        return try MLGraphBuilderImpl.call_where(instance, condition, trueValue, falseValue, options);
    }

    pub fn call_build(instance: *runtime.Instance, outputs: MLNamedOperands) anyerror!runtime.JSValue {
        if (comptime !implemented.call_build) @compileError("MLGraphBuilderImpl declares no call_build: MLGraphBuilder.build is not implemented");

        return try MLGraphBuilderImpl.call_build(instance, outputs);
    }

    pub fn call_prelu(instance: *runtime.Instance, input: *runtime.Instance, slope: *runtime.Instance, options: webidl.Opt(MLOperatorOptions)) anyerror!*runtime.Instance {
        if (comptime !implemented.call_prelu) @compileError("MLGraphBuilderImpl declares no call_prelu: MLGraphBuilder.prelu is not implemented");

        return try MLGraphBuilderImpl.call_prelu(instance, input, slope, options);
    }

    pub fn call_constant__1(instance: *runtime.Instance, dataType: MLOperandDataType, value: MLNumber) anyerror!*runtime.Instance {
        if (comptime @hasDecl(MLGraphBuilderImpl, "call_constant__1")) {
            return try MLGraphBuilderImpl.call_constant__1(instance, dataType, value);
        } else {
            return error.NotImplemented;
        }
    }

    pub fn call_constant__2(instance: *runtime.Instance, tensor: *runtime.Instance) anyerror!*runtime.Instance {
        if (comptime @hasDecl(MLGraphBuilderImpl, "call_constant__2")) {
            return try MLGraphBuilderImpl.call_constant__2(instance, tensor);
        } else {
            return error.NotImplemented;
        }
    }

    /// WebIDL overload sets: every overload of each overloaded operation,
    /// in IDL order, for the overload resolution algorithm
    /// (webidl.overload_resolution). The binding is installed for the first
    /// overload and forwards to the one the arguments select.
    pub const overloads = .{
        .{ "constant", &[_]webidl.overload_resolution.Overload{
            .{ .function = "call_constant", .args = &.{ .{ .kinds = &.{.dictionary} }, .{ .kinds = &.{ .array_buffer, .{ .typed_array = "Int8Array" }, .{ .typed_array = "Int16Array" }, .{ .typed_array = "Int32Array" }, .{ .typed_array = "Uint8Array" }, .{ .typed_array = "Uint16Array" }, .{ .typed_array = "Uint32Array" }, .{ .typed_array = "Uint8ClampedArray" }, .{ .typed_array = "BigInt64Array" }, .{ .typed_array = "BigUint64Array" }, .{ .typed_array = "Float16Array" }, .{ .typed_array = "Float32Array" }, .{ .typed_array = "Float64Array" }, .data_view } } } },
            .{ .function = "call_constant__1", .implemented = @hasDecl(MLGraphBuilderImpl, "call_constant__1"), .args = &.{ .{ .kinds = &.{.string} }, .{ .kinds = &.{ .bigint, .numeric } } } },
            .{ .function = "call_constant__2", .implemented = @hasDecl(MLGraphBuilderImpl, "call_constant__2"), .args = &.{.{ .kinds = &.{(if (@hasDecl(@import("interfaces"), "MLTensor")) webidl.overload_resolution.Kind{ .interface = runtime.typeId(@import("interfaces").MLTensor.State) } else .other)} }} },
        } },
    };

    /// WebIDL sequence arguments: the slice parameters that are one sequence
    /// argument, converted in their place, never a variadic (bit i = argument i).
    pub const sequence_arguments = .{
        .{ "call_expand", 0b10 },
        .{ "call_reshape", 0b10 },
        .{ "call_slice", 0b110 },
        .{ "call_tile", 0b10 },
        .{ "call_concat", 0b1 },
        .{ "call_pad", 0b110 },
    };

    /// WebIDL interface types: the interface each interface-typed argument
    /// and attribute value converts to - a TypeError unless the value implements
    /// it (function, argument index - an attribute setter's value is 0 -,
    /// interface; a nullable, sequence or record value by its elements').
    pub const interface_arguments = .{
        .{ "call_sin", 0, "MLOperand" },
        .{ "call_lesser", 0, "MLOperand" },
        .{ "call_lesser", 1, "MLOperand" },
        .{ "call_isNaN", 0, "MLOperand" },
        .{ "call_notEqual", 0, "MLOperand" },
        .{ "call_notEqual", 1, "MLOperand" },
        .{ "call_roundEven", 0, "MLOperand" },
        .{ "call_sign", 0, "MLOperand" },
        .{ "call_gru", 0, "MLOperand" },
        .{ "call_gru", 1, "MLOperand" },
        .{ "call_gru", 2, "MLOperand" },
        .{ "call_averagePool2d", 0, "MLOperand" },
        .{ "call_scatterND", 0, "MLOperand" },
        .{ "call_scatterND", 1, "MLOperand" },
        .{ "call_scatterND", 2, "MLOperand" },
        .{ "call_sigmoid", 0, "MLOperand" },
        .{ "call_softsign", 0, "MLOperand" },
        .{ "call_reduceSumSquare", 0, "MLOperand" },
        .{ "call_linear", 0, "MLOperand" },
        .{ "call_reduceLogSum", 0, "MLOperand" },
        .{ "call_argMin", 0, "MLOperand" },
        .{ "call_batchNormalization", 0, "MLOperand" },
        .{ "call_batchNormalization", 1, "MLOperand" },
        .{ "call_batchNormalization", 2, "MLOperand" },
        .{ "call_cumulativeSum", 0, "MLOperand" },
        .{ "call_abs", 0, "MLOperand" },
        .{ "call_cos", 0, "MLOperand" },
        .{ "call_gemm", 0, "MLOperand" },
        .{ "call_gemm", 1, "MLOperand" },
        .{ "call_reduceL2", 0, "MLOperand" },
        .{ "call_softmax", 0, "MLOperand" },
        .{ "call_min", 0, "MLOperand" },
        .{ "call_min", 1, "MLOperand" },
        .{ "call_elu", 0, "MLOperand" },
        .{ "call_logicalOr", 0, "MLOperand" },
        .{ "call_logicalOr", 1, "MLOperand" },
        .{ "call_gatherElements", 0, "MLOperand" },
        .{ "call_gatherElements", 1, "MLOperand" },
        .{ "call_clamp", 0, "MLOperand" },
        .{ "call_sqrt", 0, "MLOperand" },
        .{ "call_relu", 0, "MLOperand" },
        .{ "call_split", 0, "MLOperand" },
        .{ "call_expand", 0, "MLOperand" },
        .{ "call_floor", 0, "MLOperand" },
        .{ "call_gelu", 0, "MLOperand" },
        .{ "call_matmul", 0, "MLOperand" },
        .{ "call_matmul", 1, "MLOperand" },
        .{ "call_reduceL1", 0, "MLOperand" },
        .{ "call_cast", 0, "MLOperand" },
        .{ "call_reduceSum", 0, "MLOperand" },
        .{ "call_reshape", 0, "MLOperand" },
        .{ "call_slice", 0, "MLOperand" },
        .{ "call_convTranspose2d", 0, "MLOperand" },
        .{ "call_convTranspose2d", 1, "MLOperand" },
        .{ "call_max", 0, "MLOperand" },
        .{ "call_max", 1, "MLOperand" },
        .{ "call_logicalAnd", 0, "MLOperand" },
        .{ "call_logicalAnd", 1, "MLOperand" },
        .{ "call_add", 0, "MLOperand" },
        .{ "call_add", 1, "MLOperand" },
        .{ "call_quantizeLinear", 0, "MLOperand" },
        .{ "call_quantizeLinear", 1, "MLOperand" },
        .{ "call_quantizeLinear", 2, "MLOperand" },
        .{ "call_sub", 0, "MLOperand" },
        .{ "call_sub", 1, "MLOperand" },
        .{ "call_erf", 0, "MLOperand" },
        .{ "call_neg", 0, "MLOperand" },
        .{ "call_ceil", 0, "MLOperand" },
        .{ "call_tile", 0, "MLOperand" },
        .{ "call_gatherND", 0, "MLOperand" },
        .{ "call_gatherND", 1, "MLOperand" },
        .{ "call_leakyRelu", 0, "MLOperand" },
        .{ "call_gather", 0, "MLOperand" },
        .{ "call_gather", 1, "MLOperand" },
        .{ "call_reduceMin", 0, "MLOperand" },
        .{ "call_lstmCell", 0, "MLOperand" },
        .{ "call_lstmCell", 1, "MLOperand" },
        .{ "call_lstmCell", 2, "MLOperand" },
        .{ "call_lstmCell", 3, "MLOperand" },
        .{ "call_lstmCell", 4, "MLOperand" },
        .{ "call_lstm", 0, "MLOperand" },
        .{ "call_lstm", 1, "MLOperand" },
        .{ "call_lstm", 2, "MLOperand" },
        .{ "call_lesserOrEqual", 0, "MLOperand" },
        .{ "call_lesserOrEqual", 1, "MLOperand" },
        .{ "call_reverse", 0, "MLOperand" },
        .{ "call_isInfinite", 0, "MLOperand" },
        .{ "call_equal", 0, "MLOperand" },
        .{ "call_equal", 1, "MLOperand" },
        .{ "call_reduceLogSumExp", 0, "MLOperand" },
        .{ "call_exp", 0, "MLOperand" },
        .{ "call_layerNormalization", 0, "MLOperand" },
        .{ "call_logicalXor", 0, "MLOperand" },
        .{ "call_logicalXor", 1, "MLOperand" },
        .{ "call_hardSigmoid", 0, "MLOperand" },
        .{ "call_hardSwish", 0, "MLOperand" },
        .{ "call_reciprocal", 0, "MLOperand" },
        .{ "call_gruCell", 0, "MLOperand" },
        .{ "call_gruCell", 1, "MLOperand" },
        .{ "call_gruCell", 2, "MLOperand" },
        .{ "call_gruCell", 3, "MLOperand" },
        .{ "call_logicalNot", 0, "MLOperand" },
        .{ "call_tan", 0, "MLOperand" },
        .{ "call_maxPool2d", 0, "MLOperand" },
        .{ "call_triangular", 0, "MLOperand" },
        .{ "call_identity", 0, "MLOperand" },
        .{ "call_log", 0, "MLOperand" },
        .{ "call_transpose", 0, "MLOperand" },
        .{ "call_dequantizeLinear", 0, "MLOperand" },
        .{ "call_dequantizeLinear", 1, "MLOperand" },
        .{ "call_dequantizeLinear", 2, "MLOperand" },
        .{ "call_concat", 0, "MLOperand" },
        .{ "call_conv2d", 0, "MLOperand" },
        .{ "call_conv2d", 1, "MLOperand" },
        .{ "call_pow", 0, "MLOperand" },
        .{ "call_pow", 1, "MLOperand" },
        .{ "call_l2Pool2d", 0, "MLOperand" },
        .{ "call_mul", 0, "MLOperand" },
        .{ "call_mul", 1, "MLOperand" },
        .{ "call_argMax", 0, "MLOperand" },
        .{ "call_div", 0, "MLOperand" },
        .{ "call_div", 1, "MLOperand" },
        .{ "call_greater", 0, "MLOperand" },
        .{ "call_greater", 1, "MLOperand" },
        .{ "call_reduceMax", 0, "MLOperand" },
        .{ "call_reduceMean", 0, "MLOperand" },
        .{ "call_constant__2", 0, "MLTensor" },
        .{ "call_greaterOrEqual", 0, "MLOperand" },
        .{ "call_greaterOrEqual", 1, "MLOperand" },
        .{ "call_reduceProduct", 0, "MLOperand" },
        .{ "call_resample2d", 0, "MLOperand" },
        .{ "call_pad", 0, "MLOperand" },
        .{ "call_scatterElements", 0, "MLOperand" },
        .{ "call_scatterElements", 1, "MLOperand" },
        .{ "call_scatterElements", 2, "MLOperand" },
        .{ "call_instanceNormalization", 0, "MLOperand" },
        .{ "call_softplus", 0, "MLOperand" },
        .{ "call_tanh", 0, "MLOperand" },
        .{ "call_where", 0, "MLOperand" },
        .{ "call_where", 1, "MLOperand" },
        .{ "call_where", 2, "MLOperand" },
        .{ "call_build", 0, "MLOperand" },
        .{ "call_prelu", 0, "MLOperand" },
        .{ "call_prelu", 1, "MLOperand" },
    };

    /// WebIDL [EnforceRange]: the integer arguments and attribute values
    /// whose conversion takes that branch of ConvertToInt (bit i = argument i;
    /// an attribute setter's value is bit 0).
    pub const enforce_range = .{
        .{ "call_gru", 0b11000 },
        .{ "call_argMin", 0b10 },
        .{ "call_softmax", 0b10 },
        .{ "call_lstmCell", 0b100000 },
        .{ "call_lstm", 0b11000 },
        .{ "call_gruCell", 0b10000 },
        .{ "call_concat", 0b10 },
        .{ "call_argMax", 0b10 },
    };

    /// WebIDL: operations whose return type is a promise - an exception in
    /// their steps becomes a rejected promise.
    pub const promise_returning = .{
        "call_build",
    };

    /// GH #216 (src/webidl/AGENTS.md, "Names are the binding map"): whether
    /// each member function has steps - the impl's function, or steps this file
    /// writes itself. A member is exposed if and only if it does: the Meta
    /// tables keep only these rows (webidl.exposure).
    pub const implemented = .{
        .call_sin = false, // MLGraphBuilderImpl.call_sin is a NotImplemented stub
        .call_lesser = false, // MLGraphBuilderImpl.call_lesser is a NotImplemented stub
        .call_isNaN = false, // MLGraphBuilderImpl.call_isNaN is a NotImplemented stub
        .call_notEqual = false, // MLGraphBuilderImpl.call_notEqual is a NotImplemented stub
        .call_roundEven = false, // MLGraphBuilderImpl.call_roundEven is a NotImplemented stub
        .call_sign = false, // MLGraphBuilderImpl.call_sign is a NotImplemented stub
        .call_gru = false, // MLGraphBuilderImpl.call_gru is a NotImplemented stub
        .call_averagePool2d = false, // MLGraphBuilderImpl.call_averagePool2d is a NotImplemented stub
        .call_scatterND = false, // MLGraphBuilderImpl.call_scatterND is a NotImplemented stub
        .call_sigmoid = false, // MLGraphBuilderImpl.call_sigmoid is a NotImplemented stub
        .call_softsign = false, // MLGraphBuilderImpl.call_softsign is a NotImplemented stub
        .call_reduceSumSquare = false, // MLGraphBuilderImpl.call_reduceSumSquare is a NotImplemented stub
        .call_linear = false, // MLGraphBuilderImpl.call_linear is a NotImplemented stub
        .call_reduceLogSum = false, // MLGraphBuilderImpl.call_reduceLogSum is a NotImplemented stub
        .call_argMin = false, // MLGraphBuilderImpl.call_argMin is a NotImplemented stub
        .call_batchNormalization = false, // MLGraphBuilderImpl.call_batchNormalization is a NotImplemented stub
        .call_cumulativeSum = false, // MLGraphBuilderImpl.call_cumulativeSum is a NotImplemented stub
        .call_abs = false, // MLGraphBuilderImpl.call_abs is a NotImplemented stub
        .call_cos = false, // MLGraphBuilderImpl.call_cos is a NotImplemented stub
        .call_gemm = false, // MLGraphBuilderImpl.call_gemm is a NotImplemented stub
        .call_reduceL2 = false, // MLGraphBuilderImpl.call_reduceL2 is a NotImplemented stub
        .call_softmax = false, // MLGraphBuilderImpl.call_softmax is a NotImplemented stub
        .call_min = false, // MLGraphBuilderImpl.call_min is a NotImplemented stub
        .call_elu = false, // MLGraphBuilderImpl.call_elu is a NotImplemented stub
        .call_logicalOr = false, // MLGraphBuilderImpl.call_logicalOr is a NotImplemented stub
        .call_gatherElements = false, // MLGraphBuilderImpl.call_gatherElements is a NotImplemented stub
        .call_clamp = false, // MLGraphBuilderImpl.call_clamp is a NotImplemented stub
        .call_sqrt = false, // MLGraphBuilderImpl.call_sqrt is a NotImplemented stub
        .call_relu = false, // MLGraphBuilderImpl.call_relu is a NotImplemented stub
        .call_split = false, // MLGraphBuilderImpl.call_split is a NotImplemented stub
        .call_expand = false, // MLGraphBuilderImpl.call_expand is a NotImplemented stub
        .call_floor = false, // MLGraphBuilderImpl.call_floor is a NotImplemented stub
        .call_gelu = false, // MLGraphBuilderImpl.call_gelu is a NotImplemented stub
        .call_matmul = false, // MLGraphBuilderImpl.call_matmul is a NotImplemented stub
        .call_reduceL1 = false, // MLGraphBuilderImpl.call_reduceL1 is a NotImplemented stub
        .call_cast = false, // MLGraphBuilderImpl.call_cast is a NotImplemented stub
        .call_reduceSum = false, // MLGraphBuilderImpl.call_reduceSum is a NotImplemented stub
        .call_reshape = false, // MLGraphBuilderImpl.call_reshape is a NotImplemented stub
        .call_slice = false, // MLGraphBuilderImpl.call_slice is a NotImplemented stub
        .call_convTranspose2d = false, // MLGraphBuilderImpl.call_convTranspose2d is a NotImplemented stub
        .call_max = false, // MLGraphBuilderImpl.call_max is a NotImplemented stub
        .call_logicalAnd = false, // MLGraphBuilderImpl.call_logicalAnd is a NotImplemented stub
        .call_add = false, // MLGraphBuilderImpl.call_add is a NotImplemented stub
        .call_quantizeLinear = false, // MLGraphBuilderImpl.call_quantizeLinear is a NotImplemented stub
        .call_sub = false, // MLGraphBuilderImpl.call_sub is a NotImplemented stub
        .call_erf = false, // MLGraphBuilderImpl.call_erf is a NotImplemented stub
        .call_neg = false, // MLGraphBuilderImpl.call_neg is a NotImplemented stub
        .call_ceil = false, // MLGraphBuilderImpl.call_ceil is a NotImplemented stub
        .call_tile = false, // MLGraphBuilderImpl.call_tile is a NotImplemented stub
        .call_gatherND = false, // MLGraphBuilderImpl.call_gatherND is a NotImplemented stub
        .call_leakyRelu = false, // MLGraphBuilderImpl.call_leakyRelu is a NotImplemented stub
        .call_gather = false, // MLGraphBuilderImpl.call_gather is a NotImplemented stub
        .call_reduceMin = false, // MLGraphBuilderImpl.call_reduceMin is a NotImplemented stub
        .call_lstmCell = false, // MLGraphBuilderImpl.call_lstmCell is a NotImplemented stub
        .call_lstm = false, // MLGraphBuilderImpl.call_lstm is a NotImplemented stub
        .call_lesserOrEqual = false, // MLGraphBuilderImpl.call_lesserOrEqual is a NotImplemented stub
        .call_reverse = false, // MLGraphBuilderImpl.call_reverse is a NotImplemented stub
        .call_isInfinite = false, // MLGraphBuilderImpl.call_isInfinite is a NotImplemented stub
        .call_input = false, // MLGraphBuilderImpl.call_input is a NotImplemented stub
        .call_equal = false, // MLGraphBuilderImpl.call_equal is a NotImplemented stub
        .call_reduceLogSumExp = false, // MLGraphBuilderImpl.call_reduceLogSumExp is a NotImplemented stub
        .call_exp = false, // MLGraphBuilderImpl.call_exp is a NotImplemented stub
        .call_layerNormalization = false, // MLGraphBuilderImpl.call_layerNormalization is a NotImplemented stub
        .call_logicalXor = false, // MLGraphBuilderImpl.call_logicalXor is a NotImplemented stub
        .call_hardSigmoid = false, // MLGraphBuilderImpl.call_hardSigmoid is a NotImplemented stub
        .call_hardSwish = false, // MLGraphBuilderImpl.call_hardSwish is a NotImplemented stub
        .call_reciprocal = false, // MLGraphBuilderImpl.call_reciprocal is a NotImplemented stub
        .call_gruCell = false, // MLGraphBuilderImpl.call_gruCell is a NotImplemented stub
        .call_logicalNot = false, // MLGraphBuilderImpl.call_logicalNot is a NotImplemented stub
        .call_tan = false, // MLGraphBuilderImpl.call_tan is a NotImplemented stub
        .call_maxPool2d = false, // MLGraphBuilderImpl.call_maxPool2d is a NotImplemented stub
        .call_triangular = false, // MLGraphBuilderImpl.call_triangular is a NotImplemented stub
        .call_identity = false, // MLGraphBuilderImpl.call_identity is a NotImplemented stub
        .call_log = false, // MLGraphBuilderImpl.call_log is a NotImplemented stub
        .call_transpose = false, // MLGraphBuilderImpl.call_transpose is a NotImplemented stub
        .call_dequantizeLinear = false, // MLGraphBuilderImpl.call_dequantizeLinear is a NotImplemented stub
        .call_concat = false, // MLGraphBuilderImpl.call_concat is a NotImplemented stub
        .call_conv2d = false, // MLGraphBuilderImpl.call_conv2d is a NotImplemented stub
        .call_pow = false, // MLGraphBuilderImpl.call_pow is a NotImplemented stub
        .call_l2Pool2d = false, // MLGraphBuilderImpl.call_l2Pool2d is a NotImplemented stub
        .call_mul = false, // MLGraphBuilderImpl.call_mul is a NotImplemented stub
        .call_argMax = false, // MLGraphBuilderImpl.call_argMax is a NotImplemented stub
        .call_div = false, // MLGraphBuilderImpl.call_div is a NotImplemented stub
        .call_greater = false, // MLGraphBuilderImpl.call_greater is a NotImplemented stub
        .call_reduceMax = false, // MLGraphBuilderImpl.call_reduceMax is a NotImplemented stub
        .call_reduceMean = false, // MLGraphBuilderImpl.call_reduceMean is a NotImplemented stub
        .call_constant = webidl.exposure.overloadSet("MLGraphBuilder", "constant", .{ false, @hasDecl(MLGraphBuilderImpl, "call_constant__1"), @hasDecl(MLGraphBuilderImpl, "call_constant__2") }),
        .call_greaterOrEqual = false, // MLGraphBuilderImpl.call_greaterOrEqual is a NotImplemented stub
        .call_reduceProduct = false, // MLGraphBuilderImpl.call_reduceProduct is a NotImplemented stub
        .call_resample2d = false, // MLGraphBuilderImpl.call_resample2d is a NotImplemented stub
        .call_pad = false, // MLGraphBuilderImpl.call_pad is a NotImplemented stub
        .call_scatterElements = false, // MLGraphBuilderImpl.call_scatterElements is a NotImplemented stub
        .call_instanceNormalization = false, // MLGraphBuilderImpl.call_instanceNormalization is a NotImplemented stub
        .call_softplus = false, // MLGraphBuilderImpl.call_softplus is a NotImplemented stub
        .call_tanh = false, // MLGraphBuilderImpl.call_tanh is a NotImplemented stub
        .call_where = false, // MLGraphBuilderImpl.call_where is a NotImplemented stub
        .call_build = false, // MLGraphBuilderImpl.call_build is a NotImplemented stub
        .call_prelu = false, // MLGraphBuilderImpl.call_prelu is a NotImplemented stub
        .call_constructor = @hasDecl(MLGraphBuilderImpl, "call_constructor"),
    };
};
