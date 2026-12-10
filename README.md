# S.A Exam Tracker

A mobile-friendly CAPS/NSC study app with topic practice, paper browsing, learner analytics, and varsity application tools. Supabase Auth handles account sign-up, email confirmation, sign-in, and password resets. Supabase Postgres stores learner profiles and synced question records, and provides approved school, educator, tutor, and moderated subject-room access.

## Project layout

- Root HTML files are the current frontend routes. They remain at the root so existing links and bookmarks keep working.
- `data/subjects.js` is the shared South African FET subject catalogue used by the browser and API.
- `api/server.js` is a dependency-free Node HTTP server for static pages and local data endpoints.
- `supabase/schema.sql` creates learner, school, class, educator, tutor, practice-record, and subject-room tables, security-definer workflows, and row-level security policies.
- `supabase-config.js` holds the public Supabase project URL and anon key for the browser client.
- `NCS EXAMINATION BANK/` contains the supplied local examination papers.
- `sw.js` caches the app shell for repeat/offline page visits. PDFs are not cached automatically.

## Run the full-stack version

Install Node.js 20 or later, then from this folder run:

```powershell
npm start
```

Open `http://localhost:3000`. The app serves:

- `GET /api/health`
- `GET /api/subjects`
- `GET /api/papers?grade=12&subject=mathematics`

The papers endpoint indexes local PDFs. If it finds no match, it returns the official Department of Basic Education exam portal as the fallback source. Downloaded papers remain subject to the DBE source's terms and availability.

## Configure Supabase

1. Create a Supabase project and copy its project URL and public anon key into `supabase-config.js`. Never put a `service_role` key in browser code.
2. Run `supabase/schema.sql` in the Supabase SQL Editor. It creates the tables and policies and a signup trigger. Teacher applications remain pending until an approved school administrator approves their assignments. Learner school/class membership also remains pending until approved.
3. In Supabase Authentication settings, enable email confirmations and set the site URL and redirect allow-list to your deployed app origin and `/login.html`. Configure SMTP for dependable verification and recovery email delivery.
4. Open the app over HTTP(S), create an account, and confirm the message sent to that email address.

The anon key is intended for browser use only. Never put a `service_role` key in the frontend. Row-level security protects learner records: teachers receive school-wide percentages but can inspect detailed question records only in assigned classes and subjects; tutors see records only after a learner approves the link request. Peers do not receive post-author identity. New subject-room posts remain hidden from classmates until a moderator approves them.

### Initial school setup

School creation, classes, and the first school administrator are bootstrapped by a trusted project owner in the Supabase SQL Editor. Sign up the administrator account first, then replace the example values below with the exact school name, class names, and that account's Auth user UUID:

```sql
insert into public.schools (name)
values ('Example Secondary School')
on conflict (name) do nothing;

insert into public.school_memberships (school_id, user_id, member_role, status)
select id, 'AUTH-USER-UUID', 'school_admin', 'active'
from public.schools
where name = 'Example Secondary School'
on conflict (school_id, user_id) do update
set member_role = 'school_admin', status = 'active';

update public.profiles
set role = 'school_admin'
where id = 'AUTH-USER-UUID';

insert into public.school_classes (school_id, class_name, grade)
select id, '12A', 12
from public.schools
where name = 'Example Secondary School'
on conflict (school_id, class_name, grade) do nothing;
```

The administrator can then approve teacher applications and learner class requests in `educator.html`. Create every class a teacher requests before approving the application; approvals fail if no requested class matches. Teachers are assigned only the requested subjects and classes. For a subject prefect, a trusted administrator must set `class_memberships.member_role = 'prefect'`, `prefect_subject`, and `status = 'active'`.

## Device-stored study data

Question sets, answers, working, memo feedback, mistake flags, and troublesome-topic flags are retained locally and synced to the signed-in learner's private Supabase records when configured. Failed syncs are shown in the Study page; local data remains available. Planning and APS marks remain browser-local. The optional student number is stored in the learner's private Supabase profile and is not an identity document. The app does not currently have an official examination-results feed, so entering a student number cannot return results.

Subject-room posts are anonymous to peers, but authorised moderators can identify the author when needed. The current safety workflow is human pre-moderation, reporting, and removal; it does not claim to automatically detect all bullying or unrelated content.

Browser-based PDF/OCR extraction needs internet access for its reader libraries; text-based PDFs work best. Scanned papers may need OCR. Topic suggestions use local question-number maps and text clues and must be reviewed before saving; Gemini is not configured.

## Important limits

The APS calculator is an estimate, not an admission decision. Institution and programme rules vary. The analytics dashboard reports tracked activity and explicit learner flags; it does not infer correctness or diagnose ability. Official results, AI tutoring/invigilation, online applications, and live bursary feeds require external services and are not provided by the local API.
