const $ = s => document.querySelector(s);
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
let me, current, data, signup = false;
async function api(url, method = 'GET', body) {
  const r = await fetch('/api' + url, { method, headers: { 'Content-Type': 'application/json' }, body: body && JSON.stringify(body) });
  const j = await r.json();
  if (!r.ok) throw Object.assign(new Error(j.error), { status: r.status });
  return j;
}
const fail = e => { $('#msg').textContent = e.message; setTimeout(() => $('#msg').textContent = '', 4000); };
const input = (name, label, type = 'text', extra = 'required') => `<input name="${name}" type="${type}" placeholder="${label}" aria-label="${label}" ${extra}>`;
const form = (act, id, inner, button) => `<form data-act="${act}" data-id="${id}">${inner}<button class="main">${button}</button></form>`;
const btn = (act, id, label, extra = '') => `<button data-act="${act}" data-id="${id}" ${extra}>${label}</button>`;
async function load() {
  try { me = await api('/me'); } catch (e) { if (e.status === 401) return authView(); throw e; }
  current = me.classes.find(c => c.id === current?.id) || me.classes[0];
  data = current && await api('/classes/' + current.id);
  render();
}
function authView() {
  const extra = input('name', 'Full name') + '<select name="role" aria-label="Role"><option value="student">I am a student</option><option value="teacher">I am a teacher</option></select>' + input('teacherCode', 'Teacher invite code (teachers only)', 'text', '');
  $('#app').innerHTML = `<div class="auth card"><h1>Spectrum</h1><p>Your classes, notes and conversations.</p>${form(signup ? 'register' : 'login', 0,
    (signup ? extra : '') + input('email', 'Email', 'email') + input('password', 'Password (8+ characters)', 'password'), signup ? 'Create account' : 'Sign in')}${btn('toggle', 0, signup ? 'I have an account' : 'Create an account')}</div>`;
}
const noteForm = (act, id, n) => form(act, id, `${input('title', 'Note title', 'text', `required value="${esc(n?.title)}"`)}
  ${n ? '' : '<select name="type" aria-label="Note type"><option value="text">Text</option><option value="link">Link</option><option value="file">File</option></select>'}
  ${n?.type === 'file' ? '' : `<textarea name="body" placeholder="Text or link address" aria-label="Text or link">${esc(n?.body)}</textarea>`}
  ${!n || n.type === 'file' ? '<input type="file" name="file" aria-label="File, up to 2 MB">' : ''}`, n ? 'Save note' : 'Add note');
function render() {
  const T = me.user.role === 'teacher';
  const hue = id => (id * 67 + 180) % 360;
  const noteView = n => `<div class="note"><b>${esc(n.title)}</b>
    ${n.type === 'text' ? `<div class="pre">${esc(n.body)}</div>` : n.type === 'link' ? `<div><a href="${esc(n.body)}" target="_blank" rel="noopener noreferrer">${esc(n.body)}</a></div>` : `<div><a href="/api/notes/${n.id}/file">Download ${esc(n.filename)}</a></div>`}
    ${T ? `<small>Read by ${n.readers} of ${data.students}</small><details><summary>Edit</summary>${noteForm('edit', n.id, n)}${btn('delNote', n.id, 'Delete note')}</details>` : `<div>${btn('done', n.id, n.done ? '✓ Read' : 'Mark as read', `data-v="${n.done ? '' : 1}"`)}</div>`}</div>`;
  const folderView = f => `<article class="card"><h3>${esc(f.title)}</h3>${T ? `<div class="row">${btn('issue', f.id, f.issued ? 'Withdraw from students' : 'Issue to students', `data-v="${f.issued ? '' : 1}"`)}${btn('delFolder', f.id, 'Delete folder')}<small>${f.issued ? 'Issued' : 'Draft'}</small></div>` : `<small>${f.notes.filter(n => n.done).length} of ${f.notes.length} read</small>`}
    ${f.notes.map(noteView).join('')}${T ? `<details><summary>Add a note</summary>${noteForm('newNote', f.id)}</details>` : ''}</article>`;
  const postView = p => `<article class="card"><b>${esc(p.name)}</b> <small>${p.role}${p.folder ? ', in ' + esc(p.folder) : ''}, ${new Date(p.created + 'Z').toLocaleString()}</small><p class="pre">${esc(p.body)}</p>
    <div class="row">${['👍', '❤️', '💡', '❓'].map(e => { const r = p.reactions.find(x => x.emoji === e); return btn('react', p.id, `${e} ${r?.n || ''}`, `data-v="${e}" aria-pressed="${!!r?.mine}" ${r?.mine ? 'class="main"' : ''}`); }).join('')}</div>
    ${p.comments.map(c => `<div class="note"><b>${esc(c.name)}</b> ${esc(c.body)}</div>`).join('')}${form('comment', p.id, input('body', 'Write a comment'), 'Comment')}</article>`;
  $('#app').innerHTML = `<header><h1>Spectrum</h1><div class="row"><span>${esc(me.user.name)} (${me.user.role})</span>${btn('refresh', 0, 'Refresh')}${btn('logout', 0, 'Sign out')}</div></header>
  <nav class="row tabs">${me.classes.map(c => btn('pick', c.id, esc(c.name), `style="--h:${hue(c.id)}" class="${c.id === current.id ? 'on' : ''}"`)).join('')}</nav>
  <details ${current ? '' : 'open'}><summary>${T ? 'New class' : 'Join a class'}</summary>${T ? form('newClass', 0, input('name', 'Class name') + input('subject', 'Subject'), 'Create class') : form('join', 0, input('code', 'Class code'), 'Join class')}</details>
  ${!current ? '<p>No classes yet.</p>' : `<div class="banner" style="--h:${hue(current.id)}"><h2>${esc(current.name)}</h2>${esc(current.subject)}, taught by ${esc(current.teacher)}${T ? `<br>Class code: <b>${current.code}</b> (${data.students} students)` : ''}</div>
  <div class="cols"><section><h2>Folders</h2>${T ? form('newFolder', current.id, input('title', 'Folder title'), 'Create folder') : ''}${data.folders.map(folderView).join('') || '<p>No folders yet.</p>'}</section>
  <section><h2>Class feed</h2>${form('post', current.id, `<textarea name="body" required placeholder="Ask or share something" aria-label="Post"></textarea><select name="folderId" aria-label="Topic"><option value="">Whole class</option>${data.folders.map(f => `<option value="${f.id}">${esc(f.title)}</option>`).join('')}</select>`, 'Post')}${data.posts.map(postView).join('') || '<p>Start the conversation.</p>'}</section></div>`}`;
}
const routes = { register: () => ['/register', 'POST'], login: () => ['/login', 'POST'], logout: () => ['/logout', 'POST'], newClass: () => ['/classes', 'POST'], join: () => ['/join', 'POST'],
  newFolder: i => [`/classes/${i}/folders`, 'POST'], issue: (i, v) => [`/folders/${i}`, 'PATCH', { issued: !!v }], delFolder: i => [`/folders/${i}`, 'DELETE'],
  newNote: i => [`/folders/${i}/notes`, 'POST'], edit: i => [`/notes/${i}`, 'PUT'], delNote: i => [`/notes/${i}`, 'DELETE'], done: (i, v) => [`/notes/${i}/progress`, 'PUT', { done: !!v }],
  post: i => [`/classes/${i}/posts`, 'POST'], comment: i => [`/posts/${i}/comments`, 'POST'], react: (i, v) => [`/posts/${i}/react`, 'POST', { emoji: v }] };
async function act(name, id, v, body) {
  const [url, method, fixed] = routes[name](id, v);
  await api(url, method, fixed || body || {});
  if (name === 'logout') current = null;
  await load();
}
document.addEventListener('submit', async e => {
  e.preventDefault();
  const f = e.target, body = Object.fromEntries(new FormData(f)), file = body.file;
  delete body.file;
  try {
    if (file?.size) {
      if (file.size > 2e6) throw new Error('Files must be under 2 MB');
      body.filename = file.name;
      body.data = await new Promise(ok => { const r = new FileReader(); r.onload = () => ok(r.result.split(',')[1]); r.readAsDataURL(file); });
    }
    await act(f.dataset.act, f.dataset.id, '', body);
  } catch (x) { fail(x); }
});
document.addEventListener('click', e => {
  const b = e.target.closest('button[data-act]');
  if (!b) return;
  const { act: a, id, v } = b.dataset;
  if (a === 'toggle') { signup = !signup; return authView(); }
  if (a === 'pick') { current = me.classes.find(c => c.id == id); return load().catch(fail); }
  if (a === 'refresh') return load().catch(fail);
  if (a.startsWith('del') && !confirm('Delete this permanently?')) return;
  act(a, id, v).catch(fail);
});
load().catch(fail);
