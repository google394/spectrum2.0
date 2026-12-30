import { randomBytes, scryptSync, timingSafeEqual, createHash } from 'node:crypto';
import { one, run } from './db.js';
export class Fail extends Error { constructor(status, msg) { super(msg); this.status = status; } }
export const text = (v, max = 200) => {
  if (typeof v !== 'string' || !v.trim() || v.length > max) throw new Fail(400, `Fill in every field (up to ${max} characters)`);
  return v.trim();
};
export const hash = (pw, salt = randomBytes(16).toString('hex')) => `${salt}:${scryptSync(pw, salt, 32).toString('hex')}`;
export const verify = (pw, stored) => timingSafeEqual(Buffer.from(hash(pw, stored.split(':')[0])), Buffer.from(stored));
const digest = t => createHash('sha256').update(t).digest('hex');
const token = req => /(?:^|; )sid=([a-f0-9]+)/.exec(req.headers.cookie || '')?.[1] || '';
const cookie = (res, v, age) => res.setHeader('Set-Cookie', `sid=${v}; HttpOnly; SameSite=Strict; Path=/; Max-Age=${age}${process.env.NODE_ENV === 'production' ? '; Secure' : ''}`);
export function login(res, userId) {
  const t = randomBytes(32).toString('hex');
  run('INSERT INTO sessions VALUES(?,?,?)', digest(t), userId, Date.now() + 6048e5);
  cookie(res, t, 604800);
}
export function logout(req, res) { run('DELETE FROM sessions WHERE token=?', digest(token(req))); cookie(res, '', 0); }
export function auth(req, res, next) {
  req.user = one('SELECT u.id,u.name,u.role FROM sessions s JOIN users u ON u.id=s.user_id WHERE token=? AND expires>?', digest(token(req)), Date.now());
  if (!req.user) throw new Fail(401, 'Please sign in');
  next();
}
export const only = role => (req, res, next) => { if (req.user.role !== role) throw new Fail(403, `Only ${role}s can do this`); next(); };
