# Alodokter Appointment Booking System

This project is a high performance, concurrent-safe backend for an Appointment Booking System. It allows patients to securely and reliably schedule consultations with doctors, ensuring strict data integrity and preventing common issues like double booking under heavy load.

## Architecture and Technical Choices

### 1. Database: PostgreSQL
**Why PostgreSQL over MongoDB/MySQL?**
The core functionality of this application strictly demands zero overlapping time slots for doctors. Preventing overlapping schedules in a highly concurrent environment (like millions of simultaneous requests) is notoriously difficult.
*   **Data Integrity & Concurrency:** PostgreSQL natively supports **Exclusion Constraints** combined with `tsrange` (timestamp ranges). This allows us to guarantee, at the absolute lowest database level, that no two appointments for the same doctor can overlap. Trying to enforce this at the application level (using Ruby or a NoSQL database like MongoDB) often leads to race conditions when multiple nodes are writing simultaneously. 
*   **Atomicity:** PostgreSQL's robust transaction engine handles these concurrency guarantees much better than NoSQL alternatives for this specific use case.

### 2. Concurrency Strategy: `btree_gist` Extension
**Why this extension?**
To enforce the PostgreSQL Exclusion Constraint, I used the `btree_gist` extension. It allows us to combine a standard equality check (doctor must be the same) with an overlap check (`&&`) on the timestamp range natively in the database indexing layer.

### 3. Rate Limiting: `rack-attack`
**Why rack-attack?**
To protect the `POST /appointments` endpoint from brute-force attacks, spam bots, and DoS attacks, I implemented rate limiting. `rack-attack` is a standard Rack middleware for Ruby web apps that drops traffic *before* it even hits the Rails routing engine, saving significant CPU and memory resources under attack. Currently, it's configured to block IPs making more than 5 requests per 10 seconds.

### 4. Double Submission Prevention
Accidental double-clicks from the frontend, or network retry loops from mobile clients, can cause multiple identical requests. To prevent this, I:
*   Added a **Unique Index** in PostgreSQL on `[doctor_id, patient_id, start_time]` to ensure a patient can't fire the exact same request twice.
*   Implemented client-side debouncing in the minimal UI (`public/index.html`) to disable the submission button visually via JavaScript.

### 5. Testing: `rspec-rails`
**Why RSpec?**
RSpec is the industry standard for behavior-driven development (BDD) in Ruby. I chose RSpec because of its highly readable syntax for testing request payloads, ensuring the concurrency constraints naturally bubble up the correct HTTP `409 Conflict` errors during parallel execution scenarios.

## Setup and Running Locally

### Prerequisites
*   Ruby 3.x
*   Docker (for PostgreSQL)

### 1. Start the Database
I use Docker to spin up PostgreSQL quickly without needing a complex local installation:
```bash
docker-compose up -d
```

### 2. Setup the Application
Install the gems, create the database, run migrations, and inject the seed data:
```bash
bundle install
bin/rails db:create
bin/rails db:migrate
bin/rails db:seed
```

### 3. Run the Server
```bash
bin/rails server
```

### 4. Test the API Endpoints via the Minimal UI
The application includes a minimal Vanilla HTML/JS UI strictly for testing the flow. 
Open your browser and navigate to:
```
http://localhost:3000/index.html
```

*(Note: The database is seeded with Doctor IDs `1`, `2`, `3`, `4` and Patient IDs `1`, `2`, `3` for testing).*

## Running Tests
To verify all concurrency rules and API logic, run the automated test suite:
```bash
bin/rails db:test:prepare
bundle exec rspec
```

## API Documentation

### Book Appointment
`POST /appointments`

**Expected Payload:**
```json
{
  "doctor_id": 1,
  "patient_id": 1,
  "start_time": "2026-02-10T10:00:00Z",
  "end_time": "2026-02-10T10:30:00Z"
}
```

**Responses:**
*   `201 Created`: Successfully booked.
*   `409 Conflict`: Overlapping time slot for the doctor, or double-submission detected.
*   `429 Too Many Requests`: Rate limiter triggered.
*   `422 Unprocessable Entity`: Bad parameters or invalid date formats.
*   `401 Unauthorized`: Missing `patient_id` (mocked authentication scope).

<br>
<br>
<br>
<br>
<br>


# Answer For Technical Questions

## Task B – Data & Performance (Short Answer)
### 1. If the appointment data grows to millions of records, how would you handle:

* **Indexing**: For the indexing part, I think B-tree indexes would work well on fields that get queried a lot, like maybe a compound one with `doctor_id` and `start_time`. That should make reads faster, especially for checking schedules. And for `patient_id` with `start_time` too, since overlaps could be an issue. We already have that `btree_gist` exclusion thing for the timestamp ranges, which handles write concurrency by stopping overlaps without too much trouble. It seems efficient enough for that.
* **Pagination**: Pagination is tricky when you have millions of rows. Offset-based stuff, like `OFFSET X LIMIT Y`, starts slow because the database has to skip all those rows first. I would switch to keyset pagination instead, using a cursor on an indexed column, say `WHERE id > last_seen_id ORDER BY id LIMIT 20`. That way, it stays quick no matter how big the data gets, constant time basically
* **Query Optimization**: On query optimization, avoiding `SELECT *` is obvious, just pull what you need. I would run `EXPLAIN ANALYZE` to spot the slow ones and add indexes where they are missing. For read-heavy things like doctor availability, caching in Redis at the app level could help take some load off the database. It might get messy if not set up right, but that part stands out as useful. Some queries might still lag if traffic spikes, I am not totally sure.

### 2. In your opinion, is MongoDB suitable for this use case? Why or why not? 

* `MongoDB` works well for things like flexible schemas and handling lots of writes or scaling out horizontally. But in this appointment booking setup, it does not fit as nicely as something like `PostgreSQL`. The main thing here is keeping data really tight, no overlapping slots for doctors especially when traffic piles up. `PostgreSQL` takes care of that right in the database with exclusion constraints and locks on rows, all that ACID stuff. If I tried to do overlap checks in `MongoDB`, it would mean building tricky logic in the app, maybe using locks from Redis or dealing with multi document transactions that could mess up under concurrency. That just adds more chances for errors, like race conditions.

## Task D – Reliability & Production Readiness

### 1. An error occurs only in production but cannot be reproduced locally. What are your steps?
* For debugging some failure in production, I would start by pulling up the logs from something centralized, `ELK` or `Datadog` maybe, and check APM tools like `New Relic` to grab the stack trace and what payload caused it. It seems important to see the exact error and context right away. Then, compare the prod setup to staging or local, look for differences in env vars, versions of stuff, or even data sizes and limits on memory or connections. If it looks like a data issue, I could try replicating it in staging with a cleaned up copy of the prod database. And if its still hard to pin down, throw in some extra logging temporarily, debug level on that part, to catch more details next time it happens.

### 2. How would you log and monitor appointment failures? 
* On logging and monitoring for appointment failures, structured logs in JSON make sense so tools can parse them easy. Include the reason, like overlapping or validation fail, plus user id, doctor id, the time slot requested, and a trace id to track the whole request. For monitoring, dashboards on 4xx and 5xx errors for that endpoint, and alerts through `PagerDuty` or `Slack` if rates go over some threshold. That way the team gets pinged quick.

### 3. If this API suddenly becomes slow, how would you investigate and mitigate the issue?

* When things slow down, first investigate via APM to spot where the holdup is, app layer, database, or Redis. If database, check slow query logs and active locks in `pg_stat_activity`, see if queries are waiting on long ones. Also look at server metrics, CPU, RAM, disk. To fix quick, scale out the app servers or up the database vertically. If a bad query, cache more aggressively to ease the db load. And for spikes or attacks, rate limiting helps drop extra traffic, buys time to fix root causes like bad indexes or those N plus one queries.

## Task E – Security Awareness
### 1. How do you ensure a patient cannot book an appointment on behalf of another patient? 

* The backend should not just take the patient_id from the client payload, that is risky. Pull the user identity from the session securely, like a JWT or cookie, then in the controller check if the patient_id matches the current user id. If not, hit them with 403 forbidden. Keeps it safe.

### 2. How should secrets (API keys, database credentials) be handled? 

* Secrets in code is a no go, never hardcode or commit to Git. Use env vars to inject at runtime. In Rails, encrypted credentials file works, master key outside repo. Or in cloud, vaults like `AWS Secrets Manager` or `HashiCorp`, rotate them too. For CI/CD, `GitHub Secrets`.

### 3. Is rate limiting necessary for this endpoint? Explain your reasoning. 
* Rate limiting feels essential for the post appointments endpoint. It does writes and those overlap checks, which eat resources on CPU and connections. Without it, someone could flood with requests, DDoS style or buggy retry, crash the pool or memory, downtime for everyone. Limit like 5 per 10 seconds per IP, using `Rack Attack` or similar, protects availability. I think that covers the basics, but maybe there is more to tweak depending on traffic patterns.

## Task F – AI‑Assisted Development
### 1. Do you use AI tools (e.g., GitHub Copilot, ChatGPT) in development?

* I use tools like Antigravity and Gemini sometimes in my coding work. They make things quicker for basic code parts, you know, the boring repetitive stuff. Or when I hit a snag, they might suggest a way out or break down some API I do not get right away. It feels like they are just assisting, not running the show. I always go over what they spit out, checking if it works and matches what the project needs. That way, I am not relying on it completely.

* In this project, i use AI to help me write the README.md for the app setup and the test cases. I also use it to help me understand the scope and the requirements of the project.

### 2. Which parts of this task should not rely solely on AI‑generated code?

* It feels like they are just assisting, not running the show. I always go over what they spit out, checking if it works and matches what the project needs. That way, I am not relying on it completely. Rate limiting and sketching out the database schema, those seem critical too. AI can pitch in for the smaller implementation bits, but the overall design, that needs someone who gets the trade offs. You have to weigh what is best based on real requirements. Then there is testing, figuring out edge cases. That part gets a bit messy, I am not totally sure how to nail it without human oversight. To make sure everything holds up reliably, yeah. It seems like humans have to drive those choices, even if AI helps along the way. Reviewing code is key, just like always.
