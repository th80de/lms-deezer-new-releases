const fs = require('fs');
const vm = require('vm');
const assert = require('assert');
const html = fs.readFileSync('HTML/EN/plugins/DeezerNewReleases/settings.html', 'utf8');
const script = html.match(/<script>([\s\S]*?)<\/script>/)[1];
function row(status, value, candidates) {
  const field = { value, classList: { contains: () => true } };
  const local = { style: {} };
  const suggestions = candidates.map(([id, different]) => ({getAttribute: key => key === 'data-id' ? String(id) : String(different)}));
  return {status, field, local, suggestions,
    querySelector: key => ({'.dnr-id': field, '.dnr-local-name': local, '.dnr-candidate': suggestions[0]})[key],
    querySelectorAll: () => suggestions};
}
const rows = [row('ambiguous', '', [[1,1],[2,0]]), row('ambiguous', '8', [[2,0]]), row('ambiguous', '0', [[3,1]]), row('missing', '', [[4,1]]), row('ambiguous', '', [])];
const handlers = {};
const table = {querySelectorAll: selector => selector.includes('ambiguous') ? rows.filter(r=>r.status==='ambiguous') : rows, addEventListener: (type, cb) => handlers[type]=cb};
const button = {addEventListener: (type, cb) => handlers.click=cb};
const document = {getElementById: id => id === 'dnr-mappings' ? table : button};
// Prototype.js replaces Array.prototype.find with detect, which cannot run on NodeLists.
const prototypeArray = {prototype: {forEach: Array.prototype.forEach, find: function () { throw new TypeError('this.each is not a function'); }}};
vm.runInNewContext(script, {document, Array: prototypeArray});
handlers.click();
assert.strictEqual(rows[0].field.value,'1');
assert.strictEqual(rows[0].local.style.color,'#e38845');
assert.strictEqual(rows[1].field.value,'8');
assert.strictEqual(rows[2].field.value,'0');
assert.strictEqual(rows[3].field.value,'');
assert.strictEqual(rows[4].field.value,'');
rows[0].field.value='2';
handlers.input({target: {...rows[0].field, closest: () => rows[0]}});
assert.strictEqual(rows[0].local.style.color,'');
console.log('Mapping button: fill, preserve, exclusion, name marking OK');
