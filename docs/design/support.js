// Minimal local renderer for the *.dc.html mockups (the hosted canvas provides the real one).
// Supports: <helmet>, <x-dc>, <sc-for list="{{x}}" as="y">, <sc-if value="{{x}}">, {{expr}} in text and
// attributes, and a `class Component extends DCLogic { renderVals() }` script with setState.
(function () {
  class DCLogic {
    constructor(p) { this.props = p || {}; this.state = {}; }
    setState(s) { Object.assign(this.state, s); window.__dcRender(); }
  }
  window.DCLogic = DCLogic;

  function evalIn(expr, scope) {
    try { return Function(...Object.keys(scope), `return (${expr});`)(...Object.values(scope)); }
    catch (e) { return undefined; }
  }
  const one = (s) => { const m = /^\s*\{\{([\s\S]+?)\}\}\s*$/.exec(s || ''); return m ? m[1] : null; };
  const fill = (s, scope) => s.replace(/\{\{([\s\S]+?)\}\}/g, (_, e) => { const v = evalIn(e, scope); return v == null ? '' : v; });

  function expand(node, scope, out) {
    if (node.nodeType === 3) { out.appendChild(document.createTextNode(fill(node.nodeValue, scope))); return; }
    if (node.nodeType !== 1) return;
    const tag = node.tagName.toLowerCase();
    if (tag === 'sc-for') {
      const list = evalIn(one(node.getAttribute('list')), scope) || [];
      const as = node.getAttribute('as') || 'item';
      list.forEach((v) => node.childNodes.forEach((c) => expand(c, { ...scope, [as]: v }, out)));
      return;
    }
    if (tag === 'sc-if') {
      if (evalIn(one(node.getAttribute('value')), scope)) node.childNodes.forEach((c) => expand(c, scope, out));
      return;
    }
    if (tag === 'script') return;
    const el = document.createElement(tag === 'x-dc' ? 'div' : tag);
    for (const a of node.attributes) {
      const e = one(a.value);
      if (/^on[A-Z]/.test(a.name) || /^on/.test(a.name) && e) {
        const fn = evalIn(e, scope);
        if (typeof fn === 'function') el.addEventListener(a.name.slice(2).toLowerCase(), fn);
      } else el.setAttribute(a.name, fill(a.value, scope));
    }
    node.childNodes.forEach((c) => expand(c, scope, el));
    out.appendChild(el);
  }

  document.addEventListener('DOMContentLoaded', () => {
    const tpl = document.querySelector('x-dc');
    const helmet = tpl.querySelector('helmet');
    if (helmet) { document.head.insertAdjacentHTML('beforeend', helmet.innerHTML); helmet.remove(); }
    const source = tpl.cloneNode(true);
    const script = document.querySelector('script[data-dc-script]');
    const Component = script ? Function('DCLogic', script.textContent + '; return Component;')(DCLogic) : null;
    const comp = Component ? new Component({}) : null;
    const host = document.createElement('div');
    tpl.replaceWith(host);
    window.__dcRender = () => {
      host.innerHTML = '';
      const vals = comp ? comp.renderVals() : {};
      source.childNodes.forEach((c) => expand(c, vals, host));
    };
    window.__dcRender();
  });
})();
