import express from 'express';
import { randomBytes } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { one, all, run } from './db.js';
import { Fail, text, hash, verify, login, logout, auth, only } from './auth.js';
const app = express(), teacher = only('teacher'), student = only('student');
app.use(express.json({ limit: '3mb' }));
app.use(express.static(fileURLToPath(new URL('../public', import.meta.url))));

app.post('/api/register', (req, res) => {
  const b = req.body, email = text(b.email), pw = text(b.password, 100);
  if (!['teacher', 'student'].includes(b.role)) throw new Fail(400, 'Choose a role');
  if (pw.length < 8) throw new Fail(400, 'Use at least 8 characters for the password');
  if (b.role === 'teacher' && b.teacherCode !== (process.env.TEACHER_CODE || 'TEACH-2026')) throw new Fail(403, 'Wrong teacher invite code');
  if (one('SELECT 1 FROM users WHERE email=?', email)) throw new Fail(409, 'That email already has an account');
  login(res, run('INSERT INTO users(name,email,password,role) VALUES(?,?,?,?)', text(b.name, 60), email, hash(pw), b.role).lastInsertRowid);
  res.json({});
});
app.post('/api/login', (req, res) => {
  const u = one('SELECT * FROM users WHERE email=?', text(req.body.email));
  if (!u || !verify(text(req.body.password, 100), u.password)) throw new Fail(401, 'Email or password is incorrect');
  login(res, u.id); res.json({});
});
app.use('/api', auth);
app.post('/api/logout', (req, res) => { logout(req, res); res.json({}); });

// Every class, folder, note and post is checked against membership here.
function member(req, classId) {
  const c = one('SELECT * FROM classes c WHERE id=? AND (teacher_id=? OR EXISTS(SELECT 1 FROM enrollments WHERE class_id=c.id AND user_id=?))', classId, req.user.id, req.user.id);
  if (!c) throw new Fail(404, 'Not found');
  return c;
}
function folder(req, id) {
  const f = one('SELECT * FROM folders WHERE id=?', id);
  if (!f) throw new Fail(404, 'Not found');
  member(req, f.class_id);
  if (req.user.role === 'student' && !f.issued) throw new Fail(404, 'Not found');
  return f;
}
function note(req) {
  const n = one('SELECT * FROM notes WHERE id=?', req.params.id);
  if (!n) throw new Fail(404, 'Not found');
  folder(req, n.folder_id); return n;
}
function post(req) {
  const p = one('SELECT * FROM posts WHERE id=?', req.params.id);
  if (!p) throw new Fail(404, 'Not found');
  p.folder_id ? folder(req, p.folder_id) : member(req, p.class_id); return p;
}

app.get('/api/me', (req, res) => res.json({ user: req.user, classes: all('SELECT c.id,c.name,c.subject,u.name teacher, CASE WHEN c.teacher_id=? THEN c.code END code FROM classes c JOIN users u ON u.id=c.teacher_id WHERE c.teacher_id=? OR c.id IN(SELECT class_id FROM enrollments WHERE user_id=?)', req.user.id, req.user.id, req.user.id) }));
app.post('/api/classes', teacher, (req, res) => {
  run('INSERT INTO classes(teacher_id,name,subject,code) VALUES(?,?,?,?)', req.user.id, text(req.body.name, 60), text(req.body.subject, 40), randomBytes(4).toString('hex').toUpperCase());
  res.json({});
});
app.post('/api/join', student, (req, res) => {
  const c = one('SELECT id FROM classes WHERE code=?', text(req.body.code, 8).toUpperCase());
  if (!c) throw new Fail(404, 'No class has that code');
  run('INSERT OR IGNORE INTO enrollments VALUES(?,?)', c.id, req.user.id); res.json({});
});

app.get('/api/classes/:id', (req, res) => {
  const c = member(req, req.params.id), uid = req.user.id, t = +(req.user.role === 'teacher');
  const folders = all('SELECT * FROM folders WHERE class_id=? AND (issued=1 OR ?)', c.id, t);
  for (const f of folders) f.notes = all('SELECT id,title,type,body,filename, EXISTS(SELECT 1 FROM progress WHERE note_id=notes.id AND user_id=?) done, (SELECT COUNT(*) FROM progress WHERE note_id=notes.id) readers FROM notes WHERE folder_id=?', uid, f.id);
  for (const f of folders) f.tests = all('SELECT * FROM tests WHERE folder_id=?', f.id).map(x => ({ id: x.id, title: x.title, questions: JSON.parse(x.questions).map(q => ({ q: q.q, options: q.options })), score: one('SELECT score FROM attempts WHERE test_id=? AND user_id=?', x.id, uid)?.score ?? null, results: t ? all('SELECT u.name,a.score FROM attempts a JOIN users u ON u.id=a.user_id WHERE test_id=?', x.id) : [] }));
  if (!t) folders.forEach(f => f.notes.forEach(n => delete n.readers));
  const posts = all('SELECT p.id,p.body,p.created,p.folder_id,u.name,u.role,f.title folder FROM posts p JOIN users u ON u.id=p.user_id LEFT JOIN folders f ON f.id=p.folder_id WHERE p.class_id=? AND (p.folder_id IS NULL OR f.issued=1 OR ?) ORDER BY p.id DESC LIMIT 50', c.id, t);
  for (const p of posts) {
    p.comments = all('SELECT c.body,u.name FROM comments c JOIN users u ON u.id=c.user_id WHERE post_id=? ORDER BY c.id', p.id);
    p.reactions = all('SELECT emoji,COUNT(*) n,MAX(user_id=?) mine FROM reactions WHERE post_id=? GROUP BY emoji', uid, p.id);
  }
  res.json({ folders, posts, students: one('SELECT COUNT(*) n FROM enrollments WHERE class_id=?', c.id).n });
});

app.post('/api/classes/:id/folders', teacher, (req, res) => {
  run('INSERT INTO folders(class_id,title) VALUES(?,?)', member(req, req.params.id).id, text(req.body.title, 80)); res.json({});
});
app.patch('/api/folders/:id', teacher, (req, res) => { run('UPDATE folders SET issued=? WHERE id=?', req.body.issued ? 1 : 0, folder(req, req.params.id).id); res.json({}); });
app.delete('/api/folders/:id', teacher, (req, res) => { run('DELETE FROM folders WHERE id=?', folder(req, req.params.id).id); res.json({}); });

function noteFields(b, old) {
  const title = text(b.title, 100), type = old?.type || b.type;
  if (type === 'file') {
    const file = b.data ? Buffer.from(text(b.data, 2_800_000), 'base64') : old?.file;
    if (!file) throw new Fail(400, 'Choose a file');
    return [title, type, '', file, b.data ? text(b.filename) : old.filename];
  }
  if (!['text', 'link'].includes(type)) throw new Fail(400, 'Unknown note type');
  const body = text(b.body, 10000);
  if (type === 'link' && !/^https?:\/\//i.test(body)) throw new Fail(400, 'Links must start with http:// or https://');
  return [title, type, body, null, null];
}
app.post('/api/folders/:id/notes', teacher, (req, res) => {
  run('INSERT INTO notes(folder_id,title,type,body,file,filename) VALUES(?,?,?,?,?,?)', folder(req, req.params.id).id, ...noteFields(req.body)); res.json({});
});
app.put('/api/notes/:id', teacher, (req, res) => {
  const n = note(req);
  run('UPDATE notes SET title=?,type=?,body=?,file=?,filename=? WHERE id=?', ...noteFields(req.body, n), n.id); res.json({});
});
app.delete('/api/notes/:id', teacher, (req, res) => { run('DELETE FROM notes WHERE id=?', note(req).id); res.json({}); });
app.get('/api/notes/:id/file', (req, res) => {
  const n = note(req);
  if (!n.file) throw new Fail(404, 'No file');
  res.attachment(n.filename).type('application/octet-stream').send(Buffer.from(n.file));
});
app.put('/api/notes/:id/progress', student, (req, res) => {
  run(req.body.done ? 'INSERT OR IGNORE INTO progress VALUES(?,?)' : 'DELETE FROM progress WHERE note_id=? AND user_id=?', note(req).id, req.user.id); res.json({});
});

app.post('/api/classes/:id/posts', (req, res) => {
  const c = member(req, req.params.id), f = req.body.folderId ? folder(req, req.body.folderId) : null;
  if (f && f.class_id !== c.id) throw new Fail(400, 'Folder is not in this class');
  run('INSERT INTO posts(class_id,folder_id,user_id,body) VALUES(?,?,?,?)', c.id, f?.id ?? null, req.user.id, text(req.body.body, 2000)); res.json({});
});
app.post('/api/posts/:id/comments', (req, res) => { run('INSERT INTO comments(post_id,user_id,body) VALUES(?,?,?)', post(req).id, req.user.id, text(req.body.body, 1000)); res.json({}); });
app.post('/api/posts/:id/react', (req, res) => {
  const a = [post(req).id, req.user.id, req.body.emoji];
  if (!['👍', '❤️', '💡', '❓'].includes(a[2])) throw new Fail(400, 'Unknown reaction');
  if (!run('DELETE FROM reactions WHERE post_id=? AND user_id=? AND emoji=?', ...a).changes) run('INSERT INTO reactions VALUES(?,?,?)', ...a);
  res.json({});
});
function quiz(req) {
  const x = one('SELECT * FROM tests WHERE id=?', req.params.id);
  if (!x) throw new Fail(404, 'Not found');
  folder(req, x.folder_id); return x;
}
app.post('/api/folders/:id/tests', teacher, (req, res) => {
  const id = folder(req, req.params.id).id;
  const qs = text(req.body.text, 8000).split(/\n\s*\n/).map(block => {
    const [q, ...o] = block.trim().split('\n').map(s => s.trim());
    const answer = o.findIndex(s => s.startsWith('*'));
    if (o.length < 2 || answer < 0) throw new Fail(400, 'Each question needs 2+ options and one marked with *');
    return { q, options: o.map(s => s.replace(/^\*\s*/, '')), answer };
  });
  run('INSERT INTO tests(folder_id,title,questions) VALUES(?,?,?)', id, text(req.body.title, 80), JSON.stringify(qs)); res.json({});
});
app.post('/api/tests/:id/submit', student, (req, res) => {
  const x = quiz(req), qs = JSON.parse(x.questions);
  const score = qs.filter((q, i) => req.body.answers?.[i] === q.answer).length;
  if (!run('INSERT OR IGNORE INTO attempts VALUES(?,?,?)', x.id, req.user.id, score).changes) throw new Fail(409, 'You already took this test');
  res.json({ score, total: qs.length });
});
app.delete('/api/tests/:id', teacher, (req, res) => { run('DELETE FROM tests WHERE id=?', quiz(req).id); res.json({}); });
app.use((err, req, res, next) => {
  if (!err.status) console.error(err);
  res.status(err.status || 500).json({ error: err.status ? err.message : 'Something went wrong' });
});
app.listen(process.env.PORT || 3000, () => console.log(`Spectrum: http://localhost:${process.env.PORT || 3000}`));
