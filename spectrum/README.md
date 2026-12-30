# Spectrum
Stack: Node.js 22.13+, Express, SQLite (built-in node:sqlite), plain HTML/CSS/JS (no build).

## Run
    npm install
    npm start        # http://localhost:3000
Settings (environment): TEACHER_CODE (default TEACH-2026; change it), PORT, DB_PATH, NODE_ENV=production (Secure cookie, needs HTTPS).

## Try it
1. Register a teacher with the invite code, create a class, a folder and a note, then Issue the folder.
2. In a private window, register a student and join with the class code.
3. Read notes, post, comment and react from both sides (Refresh shows new activity).

## Structure
server/schema.sql (tables), db.js, auth.js (sessions, roles), index.js (API); public/ (frontend).

## Assumptions
- Teachers need an invite code; students join with a class code.
- Folders start as drafts. A class has one teacher and one subject.
- Files are up to 2 MB, stored in the database.

## Not included
Password reset, login rate limiting, post moderation, live updates. Add the first three before real school use.
