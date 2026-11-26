# classic-mobile-mmorpg
Classic Mobile MMORPG — Database v0.1

This is the first original PostgreSQL database foundation for our mobile-only fantasy MMORPG.

## Included
- `sql/001_schema_and_seed.sql`: creates the `game` schema, core tables, indexes, constraints and small starter data set.
- Supports accounts, sessions, factions, classes, characters, stats, skills, maps, NPCs, monsters, loot, items, inventory, equipment, quests, clans, parties, market listings, gold ledger and combat event logging.

## Requirements
- PostgreSQL 15 or newer.
- A PostgreSQL client or managed PostgreSQL service to execute the SQL.
- The SQL file creates schema `game`; it does not create a database server or host it online.

## Run
Create an empty database first, then run:

```bash
psql -d your_database -f sql/001_schema_and_seed.sql
```

Or paste the SQL into the query editor of your PostgreSQL hosting provider.

## Important architecture rules
- The mobile client must never connect directly to PostgreSQL.
- The game server is authoritative for combat, movement validation, item ownership, gold and market transactions.
- Store password hashes only (Argon2id recommended); never store plaintext passwords.
- Keep DB credentials and session secrets on the server, never in the app.
- This is a development schema, not production-hardened. Before launch we still need migrations, backups, monitoring, anti-cheat controls, transaction-safe trading and load testing.

## Scope
This project is independent and uses original placeholder names and starter content. It does not include Knight Online source code, database dumps, assets or proprietary data.

## Current limitations / next development tasks
1. Add server-enforced account character-slot limits and faction selection rules.
2. Add transactional functions for item transfer, market purchase and gold updates.
3. Add respawn state, monster runtime state and player position persistence strategy.
4. Add PvP/PK records, clan wars, rankings and mail.
5. Add migration/version tracking and integration tests.
