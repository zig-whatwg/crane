//! Two attributes that were placeholders - a getter answering null and a
//! setter that was a NotImplemented stub - implemented as HTML reflects
//! them (GH #216: a writable attribute with a stub half is hidden whole, so
//! these two, which Chrome, Firefox and Safari all ship, are implemented
//! instead; [ruling expose1-2]).
//!
//! - popoverTargetElement (HTML 6.12, PopoverTargetAttributes): a reflected
//!   Element? attribute, HTML 2.6.1 "reflect" for an element: an explicitly
//!   set element, held weakly and only while it is a descendant of a
//!   shadow-including ancestor; otherwise the element whose ID is the
//!   popovertarget content attribute. Setting it sets the content attribute
//!   to "", and the attribute change steps forget the explicit element.
//!   (WPT html/semantics/popovers/popovertarget-reflection.html.)
//! - SVGScriptElement.crossOrigin (SVG 2, HTML's CORS settings attribute):
//!   reflects crossorigin limited to "anonymous" and "use-credentials",
//!   invalid and empty values meaning "anonymous", missing meaning null; null
//!   removes the attribute. (WPT svg/interact/scripted/
//!   script-crossorigin-reflection.html.)
const helpers = @import("edges_node_holders_helpers.zig");
const Page = helpers.Page;
const std = @import("std");
const testing = std.testing;

fn popoverTargetReflection() !void {
    const page = try Page.open();
    defer page.close();
    const result = try page.evaluate(
        \\(() => {
        \\  document.body.innerHTML = '<button id=mybutton popovertarget="mypopover">b</button><div id=mypopover popover=auto>p</div>';
        \\  const button = document.getElementById('mybutton');
        \\  const popover = document.getElementById('mypopover');
        \\  const out = [];
        \\  out.push(button.popoverTargetElement === popover);
        \\  button.popoverTargetElement = null;
        \\  out.push(button.hasAttribute('popovertarget'), button.popoverTargetElement === null);
        \\  button.popoverTargetElement = popover;
        \\  out.push(button.getAttribute('popovertarget') === '', button.popoverTargetElement === popover);
        \\  button.removeAttribute('popovertarget');
        \\  out.push(button.popoverTargetElement === null);
        \\  button.popoverTargetElement = popover;
        \\  button.setAttribute('popovertarget', 'invalid');
        \\  out.push(button.popoverTargetElement === null);
        \\  button.setAttribute('popovertarget', 'mypopover');
        \\  out.push(button.popoverTargetElement === popover);
        \\  // An explicit element outside the button's tree is not its target.
        \\  const detached = document.createElement('div');
        \\  button.popoverTargetElement = detached;
        \\  out.push(button.popoverTargetElement === null);
        \\  // input carries the mixin too.
        \\  const input = document.body.appendChild(document.createElement('input'));
        \\  input.popoverTargetElement = popover;
        \\  out.push(input.popoverTargetElement === popover);
        \\  return out.join();
        \\})()
    );
    defer testing.allocator.free(result);
    try testing.expectEqualStrings("true,false,true,true,true,true,true,true,true,true", result);
}

test "popoverTargetElement reflects popovertarget as an element, an explicit element first" {
    try helpers.onFreshThread(popoverTargetReflection);
}

fn svgScriptCrossOrigin() !void {
    const page = try Page.open();
    defer page.close();
    const result = try page.evaluate(
        \\(() => {
        \\  const make = () => document.createElementNS('http://www.w3.org/2000/svg', 'script');
        \\  const out = [String(make().crossOrigin)];
        \\  for (const value of ['', 'anonymous', 'use-credentials', 'USE-CREDENTIALS', 'invalid']) {
        \\    const script = make();
        \\    script.setAttribute('crossorigin', value);
        \\    out.push(script.crossOrigin);
        \\  }
        \\  const script = make();
        \\  script.crossOrigin = 'use-credentials';
        \\  out.push(script.getAttribute('crossorigin'));
        \\  script.crossOrigin = null;
        \\  out.push(script.hasAttribute('crossorigin'), String(script.crossOrigin));
        \\  return out.join();
        \\})()
    );
    defer testing.allocator.free(result);
    try testing.expectEqualStrings("null,anonymous,anonymous,use-credentials,use-credentials,anonymous,use-credentials,false,null", result);
}

test "SVGScriptElement.crossOrigin reflects crossorigin as a CORS settings attribute" {
    try helpers.onFreshThread(svgScriptCrossOrigin);
}
