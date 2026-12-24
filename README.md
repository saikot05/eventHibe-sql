# EventHive: Event Booking Database

A PostgreSQL database for an event booking platform. It models users, events and bookings, enforces the booking rules (seat limits, cancellations, price snapshots, organizer restriction) inside the database, and answers four reporting questions an event organizer would ask.

![PostgreSQL](https://img.shields.io/badge/PostgreSQL-336791?logo=postgresql&logoColor=white)
![Tables](https://img.shields.io/badge/tables-3-blue)
![Queries](https://img.shields.io/badge/queries-4%2F4%20verified-brightgreen)

> **Assignment:** Assignment 3 · Database Design and SQL Queries

---

## Table of Contents
1. [Overview](#1-overview)
2. [Repository Structure](#2-repository-structure)
3. [Quick Start](#3-quick-start)
4. [Entity Relationship Diagram](#4-entity-relationship-diagram)
5. [Data Model](#5-data-model)
6. [Business Rules and Enforcement](#6-business-rules-and-enforcement)
7. [Design Decisions](#7-design-decisions)
8. [Sample Data](#8-sample-data)
9. [SQL Reports](#9-sql-reports)
10. [Testing and Verification](#10-testing-and-verification)
11. [Limitations and Future Improvements](#11-limitations-and-future-improvements)
12. [Viva Video](#12-viva-video)
13. [Conclusion](#13-conclusion)

---

## 1. Overview

An EventHive organizer wants to know which events have never received a booking and how much each popular event has earned. Two rules make this harder than it looks:

- One booking can cover several tickets.
- A cancellation releases seats but must stay in the booking history.

Every report in this project accounts for both rules.

**What this project demonstrates**

| Area | Covered by |
|---|---|
| Relational modelling | 3 tables, 3 one-to-many relationships, many-to-many attendance through `bookings` |
| Data integrity | Primary keys, foreign keys, `UNIQUE`, `NOT NULL`, `DEFAULT`, `CHECK` |
| Business logic in the database | PL/pgSQL functions and triggers |
| Querying | `INNER JOIN`, `NOT EXISTS`, `WHERE`, `GROUP BY`, `HAVING`, `COUNT`, `SUM` |

---

## 2. Repository Structure

```text
.
├── README.md      Project documentation (this file)
├── schema.sql     Tables, constraints, functions and triggers
├── seed.sql       Sample dataset (5 users, 7 events, 15 bookings)
└── queries.sql    The four required reports
```

---

## 3. Quick Start

**Requirements:** PostgreSQL 13 or newer and the `psql` client.

```bash
# 1. Create a fresh database
createdb eventhive

# 2. Build the schema, load the data, run the reports
psql -d eventhive -f schema.sql
psql -d eventhive -f seed.sql
psql -d eventhive -f queries.sql
```

Run the files in this order. `seed.sql` needs the tables and triggers from `schema.sql`, and `queries.sql` needs the data.

To start over:

```bash
dropdb eventhive && createdb eventhive
```

---

## 4. Entity Relationship Diagram

**[Open the interactive ERD on drawSQL](https://drawsql.app/teams/saikot-islam/diagrams/eventhibe)**

```text
                  ┌──────────────┐
                  │    users     │
                  └──────────────┘
                   │ 1          │ 1
        organizes  │            │  makes
                   │ N          │ N
          ┌────────────┐   ┌────────────┐
          │   events   │ 1─N│  bookings  │
          └────────────┘   └────────────┘
                 receives bookings
```

### Relationships

| Relationship | Forward | Reverse | How to read it |
|---|:---:|:---:|---|
| User organizes events (`events.organizer_id`) | 1:N | N:1 | An organizer can run zero or more events. Each event has exactly one organizer. |
| User makes bookings (`bookings.attendee_id`) | 1:N | N:1 | A user can make zero or more bookings. Each booking belongs to exactly one user. |
| Event receives bookings (`bookings.event_id`) | 1:N | N:1 | An event can have zero or more bookings. Each booking is for exactly one event. |

**Attendance is many-to-many.** A user can attend many events, and an event can have many attendees. This is modelled through `bookings`, which sits between `users` and `events` and carries the extra data (tickets, price, status). The organizer relationship is separate from attendance.

---

## 5. Data Model

### `users`

| Column | Type | Constraints |
|---|---|---|
| `id` | `SERIAL` | **PK** |
| `name` | `VARCHAR(100)` | `NOT NULL` |
| `email` | `VARCHAR(255)` | `NOT NULL`, `UNIQUE` |
| `password_hash` | `TEXT` | `NOT NULL` (hash only, never plain text) |
| `role` | `VARCHAR(20)` | `NOT NULL`, `DEFAULT 'attendee'`, `CHECK (role IN ('attendee','organizer'))` |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL`, `DEFAULT now()` |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL`, `DEFAULT now()`, refreshed by trigger |

### `events`

| Column | Type | Constraints |
|---|---|---|
| `id` | `SERIAL` | **PK** |
| `title` | `VARCHAR(200)` | `NOT NULL` (not unique, events can share a title) |
| `description` | `TEXT` | `NOT NULL` |
| `category` | `VARCHAR(50)` | `NOT NULL` |
| `event_date` | `TIMESTAMPTZ` | `NOT NULL` (date, time and time zone) |
| `location` | `VARCHAR(200)` | `NOT NULL` |
| `total_seats` | `INT` | `NOT NULL`, `CHECK (total_seats > 0)` |
| `available_seats` | `INT` | `NOT NULL`, `CHECK (available_seats BETWEEN 0 AND total_seats)` |
| `price` | `DECIMAL(10,2)` | `NOT NULL`, `CHECK (price >= 0)` |
| `organizer_id` | `INT` | **FK** to `users(id)`, `NOT NULL`, `ON DELETE RESTRICT` |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL`, `DEFAULT now()` |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL`, `DEFAULT now()`, refreshed by trigger |

### `bookings`

| Column | Type | Constraints |
|---|---|---|
| `id` | `SERIAL` | **PK** |
| `event_id` | `INT` | **FK** to `events(id)`, `NOT NULL`, `ON DELETE RESTRICT` |
| `attendee_id` | `INT` | **FK** to `users(id)`, `NOT NULL`, `ON DELETE RESTRICT` |
| `tickets_booked` | `INT` | `NOT NULL`, `CHECK (tickets_booked >= 1)` |
| `total_price` | `DECIMAL(10,2)` | `NOT NULL`, `CHECK (total_price >= 0)`, fixed at booking time |
| `status` | `VARCHAR(20)` | `NOT NULL`, `DEFAULT 'confirmed'`, `CHECK (status IN ('confirmed','cancelled'))` |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL`, `DEFAULT now()` |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL`, `DEFAULT now()`, refreshed by trigger |

---

## 6. Business Rules and Enforcement

Simple rules use declarative constraints. Rules that depend on another table or on a change of state use triggers, because a `CHECK` constraint can only see the row it belongs to.

### Declarative rules

| Rule | Mechanism |
|---|---|
| Email is unique | `UNIQUE` |
| Role is attendee or organizer | `CHECK` |
| Capacity is positive | `CHECK (total_seats > 0)` |
| Available seats stay between 0 and capacity | `CHECK (available_seats BETWEEN 0 AND total_seats)` |
| Price is never negative | `CHECK (price >= 0)` |
| A booking reserves at least one ticket | `CHECK (tickets_booked >= 1)` |
| Status is confirmed or cancelled | `CHECK` |
| A user can book the same event more than once | No unique constraint on `(event_id, attendee_id)` |

### Trigger rules

| Trigger | Fires | What it does |
|---|---|---|
| `trg_users_updated_at`, `trg_events_updated_at`, `trg_bookings_updated_at` | `BEFORE UPDATE` | Sets `updated_at = now()` on every change |
| `trg_events_init_seats` | `BEFORE INSERT` on `events` | A new event starts with `available_seats = total_seats` |
| `trg_bookings_before_insert` | `BEFORE INSERT` on `bookings` | Locks the event row, rejects an organizer booking their own event, calculates `total_price = tickets_booked x current price`, rejects the booking if seats are insufficient, and reduces `available_seats` |
| `trg_bookings_before_update` | `BEFORE UPDATE` on `bookings` | Allows only `status` to change (blocks edits to `event_id`, `attendee_id`, `tickets_booked` and `total_price`), blocks re-confirming a cancelled booking, and returns the seats when a confirmed booking is cancelled |

### Booking lifecycle

```text
INSERT (confirmed)  ->  seats reduced, total_price fixed at today's price
        |
        v
UPDATE status = 'cancelled'  ->  seats returned, row stays in history
        |
        v
(final state: a cancelled booking cannot be confirmed again)
```

---

## 7. Design Decisions

| Decision | Reasoning |
|---|---|
| `CHECK` constraints instead of `ENUM` for role and status | Allowed values are easy to change later with a constraint change, without altering a type. |
| `total_price` is stored on the booking | A later price change must not rewrite old totals. Calculating it at query time would do exactly that. |
| `total_price` is calculated by a trigger, not trusted from the client | The booking total always equals tickets x the price at that moment, whatever value the caller sends. |
| Organizer rule and seat logic use triggers | They compare or update data in more than one table, which a `CHECK` cannot do. |
| `SELECT ... FOR UPDATE` on the event row inside the booking trigger | Two people booking the last seats at the same time are processed one after the other, so seats are never oversold. |
| `ON DELETE RESTRICT` on every foreign key | A user or event that has booking history cannot be deleted by accident. |
| Only the `status` of a booking can be updated | Changing tickets, event, attendee or total after booking would break the seat count, the organizer rule or the price snapshot. A wrong booking is cancelled and booked again. |
| Cancelling changes `status` and keeps the row | The assignment requires the booking history to stay. Reports exclude cancelled rows with a filter instead. |
| No unique constraint on `(event_id, attendee_id)` | A user may book the same event more than once. |
| `event_title` is not unique | Different events (for example 101 and 104) can share a title. Reports group by `id`. |
| `TIMESTAMPTZ` for every timestamp | The Dhaka offset (`+06`) is preserved, so time comparisons do not depend on the server time zone. |
| `DECIMAL(10,2)` for money | Exact two-decimal arithmetic. Floating point types are not safe for currency. |
| `password_hash` column | Only a hash is stored, never a plain password. |
| `created_at` and `updated_at` on every table | The same audit columns everywhere, filled in automatically. |
| `SERIAL` for ids | Simple auto-increment primary keys. |

---

## 8. Sample Data

[`seed.sql`](seed.sql) loads the assignment dataset: **5 users, 7 events, 15 bookings**.

The data is a **historical snapshot**. Seat counts and booking totals are already final in it. For example, event 104 raised its price from 300 to 350 after booking 7, so earlier bookings keep their original totals.

If the insert triggers stayed active during loading, they would overwrite those values:

| What would go wrong | Trigger responsible |
|---|---|
| `available_seats` reset to `total_seats` | `trg_events_init_seats` |
| `total_price` recalculated at today's price (booking 4 would become 350 instead of 300) | `trg_bookings_before_insert` |
| Seats deducted a second time | `trg_bookings_before_insert` |

So `seed.sql` does three things:

1. Disables those two triggers.
2. Inserts the data with its original ids and values.
3. Enables the triggers again and moves each sequence past its largest id with `setval`, so later inserts do not collide with the loaded ids.

New bookings made after loading go through every rule normally.

---

## 9. SQL Reports

All four reports are in [`queries.sql`](queries.sql). Output columns use the exact names the assignment requires.

### Query 1: Booking History

**Goal:** list every booking, including cancelled ones, with the attendee's name and the event's title, ordered by booking ID.

**Technique:** `INNER JOIN` across all three tables.

```sql
SELECT
  b.id AS booking_id,
  u.name AS attendee_name,
  e.id AS event_id,
  e.title AS event_title,
  b.tickets_booked,
  b.total_price,
  b.status
FROM bookings AS b
INNER JOIN users AS u ON b.attendee_id = u.id
INNER JOIN events AS e ON b.event_id = e.id
ORDER BY b.id ASC;
```

**How it works**
- `bookings` is joined to `users` through `attendee_id` and to `events` through `event_id`.
- The foreign keys guarantee every booking has a valid user and event, so an inner join loses no rows.
- There is no status filter, so cancelled bookings appear with their original total.

**Result:** 15 rows, booking 1 to 15.

---

### Query 2: Events With No Booking History

**Goal:** find events that have never received a booking. An event with only cancelled bookings still has history.

**Technique:** `NOT EXISTS`.

```sql
SELECT
  e.id AS event_id,
  e.title,
  e.category
FROM events AS e
WHERE NOT EXISTS (
  SELECT 1
  FROM bookings AS b
  WHERE b.event_id = e.id
)
ORDER BY e.id ASC;
```

**How it works**
- For each event, the subquery looks for any booking that points to it.
- `NOT EXISTS` keeps the event only when that search finds nothing.
- The subquery deliberately has no status filter. Event 106 has all its seats free, but its only booking (10) is cancelled, so it correctly does not appear.

| event_id | title | category |
|---:|---|---|
| 103 | Git Workshop | tech |
| 105 | Design Lab | workshop |

---

### Query 3: Available Tech Events

**Goal:** tech events with at least one free seat that start on or after 1 February 2027, 09:00 in Dhaka.

**Technique:** `WHERE`, `AND`, `ORDER BY`.

```sql
SELECT
  id AS event_id,
  title,
  available_seats,
  price
FROM events
WHERE category = 'tech'
  AND available_seats >= 1
  AND event_date >= TIMESTAMPTZ '2027-02-01 09:00:00+06'
ORDER BY event_date ASC, id ASC;
```

**How it works**
- Three conditions are joined with `AND`: category, seats, start time.
- The cutoff is a `TIMESTAMPTZ` literal with its `+06` offset, so the result is the same on any day and on any server time zone.
- `>=` includes an event that starts exactly at the cutoff (event 103).
- Event 104 starts later but has no seats left. Event 106 starts before the cutoff.

| event_id | title | available_seats | price |
|---:|---|---:|---:|
| 103 | Git Workshop | 20 | 0.00 |
| 101 | SQL Bootcamp | 6 | 500.00 |

---

### Query 4: Ticket Sales and Revenue

**Goal:** for events with more than two confirmed bookings, show confirmed bookings, tickets sold and revenue. Highest revenue first, smaller event ID on a tie.

**Technique:** `WHERE`, `GROUP BY`, `HAVING`, `COUNT`, `SUM`.

```sql
SELECT
  e.id AS event_id,
  e.title,
  COUNT(b.id) AS confirmed_bookings,
  SUM(b.tickets_booked) AS tickets_sold,
  SUM(b.total_price) AS revenue
FROM events AS e
INNER JOIN bookings AS b ON b.event_id = e.id
WHERE b.status = 'confirmed'
GROUP BY e.id, e.title
HAVING COUNT(b.id) > 2
ORDER BY revenue DESC, e.id ASC;
```

**How it works**
1. `WHERE` removes cancelled bookings **before** grouping, because `WHERE` filters rows.
2. `GROUP BY e.id, e.title` makes one group per event. Grouping by `id` keeps events 101 and 104 separate even though both are titled "SQL Bootcamp".
3. `HAVING COUNT(b.id) > 2` removes groups with two or fewer confirmed bookings **after** the aggregates are calculated, because `HAVING` filters groups.
4. Revenue sums the stored `total_price`, so each booking counts at the price it was made at. Event 104 earns 1950.00, not a recalculation at today's price.
5. `ORDER BY revenue DESC, e.id ASC` breaks the tie between events 101 and 107 (both 3000.00) in favour of 101.

| event_id | title | confirmed_bookings | tickets_sold | revenue |
|---:|---|---:|---:|---:|
| 101 | SQL Bootcamp | 3 | 6 | 3000.00 |
| 107 | Photo Walk | 3 | 5 | 3000.00 |
| 104 | SQL Bootcamp | 4 | 6 | 1950.00 |

Event 102 sold 5 tickets but across only 2 confirmed bookings, so it falls below the threshold.

---

## 10. Testing and Verification

### Query results

All four queries were run in PostgreSQL against the assignment dataset. Column names, row order and values match the expected output, including the edge cases:

| Edge case | Handled by |
|---|---|
| Event with only cancelled bookings still counts as booked (106) | No status filter in the `NOT EXISTS` subquery |
| Event starting exactly at the cutoff is included (103) | `>=` on the `TIMESTAMPTZ` cutoff |
| Same title, different events (101 and 104) | `GROUP BY e.id` |
| Cancelled tickets excluded from sales | `WHERE b.status = 'confirmed'` before grouping |
| Revenue tie (101 and 107) | Secondary sort on `e.id` |
| Price change after booking (event 104) | Stored `total_price` |

### Trigger checks

These transactions can be run after loading the data. `ROLLBACK` leaves the sample data untouched.

```sql
-- New booking reduces seats and fixes the price (expected: 4 seats left, total 1000.00)
BEGIN;
INSERT INTO bookings (event_id, attendee_id, tickets_booked, total_price)
VALUES (101, 3, 2, 0);
SELECT available_seats FROM events WHERE id = 101;
SELECT total_price FROM bookings ORDER BY id DESC LIMIT 1;
ROLLBACK;

-- Cancelling returns the seats (expected: 8 seats on event 101)
BEGIN;
UPDATE bookings SET status = 'cancelled' WHERE id = 1;
SELECT available_seats FROM events WHERE id = 101;
ROLLBACK;
```

Each of these must fail. Run them one at a time, because an error aborts the transaction.

```sql
-- Organizer booking their own event
INSERT INTO bookings (event_id, attendee_id, tickets_booked, total_price) VALUES (101, 1, 1, 0);

-- Not enough seats (event 104 is sold out)
INSERT INTO bookings (event_id, attendee_id, tickets_booked, total_price) VALUES (104, 3, 1, 0);

-- Re-confirming a cancelled booking
UPDATE bookings SET status = 'confirmed' WHERE id = 5;

-- Changing anything except status
UPDATE bookings SET tickets_booked = 5 WHERE id = 1;

-- Invalid role
INSERT INTO users (name, email, password_hash, role) VALUES ('X', 'x@example.com', 'h', 'admin');
```

---

## 11. Limitations and Future Improvements

| Limitation | Possible improvement |
|---|---|
| `category` is free text | Move categories into their own table with a foreign key, to avoid spelling variants |
| No indexes beyond primary keys and `email` | Add indexes on `bookings(event_id)`, `bookings(attendee_id)` and `events(category, event_date)` as the data grows |
| Seed data bypasses the insert triggers | Acceptable for a snapshot load, and documented in section 8 |
| No rule against booking an event that has already started | Add a check on `event_date` inside the booking trigger |
| Only the booking, not the event, can be cancelled | Add an event status and release or refund its bookings together |

---

## 12. Viva Video

[Viva video (Google Drive)](https://drive.google.com/drive/folders/14wdwtlwWfWXvKIQJrWqpCRo0sS7gu8Kc?usp=sharing)

---

## 13. Conclusion

EventHive models a small booking platform with three related tables and keeps the data correct inside the database. Declarative constraints guard simple rules, triggers guard the rules that span tables or depend on a change of state, and the stored price snapshot keeps history stable when prices change. The four reports show how joins, existence checks, filtering and grouping answer an organizer's questions, and why the choice of `WHERE` versus `HAVING`, and of `INNER JOIN` versus `NOT EXISTS`, changes what the numbers mean.