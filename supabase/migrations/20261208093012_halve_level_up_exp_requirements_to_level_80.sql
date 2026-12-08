-- Halve the cumulative EXP threshold required for each level from 1 through 80.
-- All authoritative level-up RPCs read this table, so the rule applies server-side.
update public.level_up
set exp = ceil(exp::numeric / 2)::bigint
where level between 1 and 80;
