// Who may read and change Omni's account data. Run with `bun test` in supabase/tests.
import { afterAll, beforeAll, expect, test } from "bun:test";
import { createTestDatabase } from "./rls-harness";

const db = await createTestDatabase({ auth: "rork" });
const alice = { userId: "usr_alice" };
const bob = { userId: "usr_bob" };
const A = "11111111-1111-1111-1111-111111111111";
const B = "22222222-2222-2222-2222-222222222222";
const tables = ["habits", "habit_logs", "runs", "friends", "feed_items", "challenges", "check_ins", "date_goals", "lift_goals", "privacy_settings", "score_days"];

beforeAll(async () => {
  await db.admin(`insert into habits (id, user_id, name) values ('${A}','usr_alice','Water'), ('${B}','usr_bob','Sauna')`);
  await db.admin(`insert into habit_logs (id, user_id, habit_id, day) values (gen_random_uuid(),'usr_alice','${A}','2026-12-01'), (gen_random_uuid(),'usr_bob','${B}','2026-12-01')`);
  await db.admin(`insert into runs (id, user_id, ran_at, miles, duration_seconds) values (gen_random_uuid(),'usr_bob', now(), 3, 1500)`);
  await db.admin(`insert into date_goals (id, user_id, name, goal_date, target_kg) values (gen_random_uuid(),'usr_bob','Trip', now(), 80)`);
  await db.admin(`insert into privacy_settings (user_id) values ('usr_bob')`);
  await db.admin(`insert into score_days (user_id, day, parts, total) values ('usr_bob','2026-12-01','[]',50)`);
});
afterAll(() => db.close());

test("a signed-out visitor reads nothing in any table", async () => {
  for (const t of tables) expect(await db.as("anon", (q) => q(`select * from ${t}`)).catch(() => [])).toEqual([]);
});

test("a user reads only their own habits and logs", async () => {
  expect(await db.as(alice, (q) => q("select name from habits"))).toEqual([{ name: "Water" }]);
  expect(await db.as(alice, (q) => q("select day from habit_logs"))).toEqual([{ day: "2026-12-01" }]);
});

test("a user sees none of another user's rows", async () => {
  for (const t of ["runs", "date_goals", "privacy_settings", "score_days"]) {
    expect(await db.as(alice, (q) => q(`select * from ${t}`))).toEqual([]);
  }
});

test("a user adds and updates their own rows", async () => {
  const added = await db.as(alice, (q) => q("insert into runs (id, ran_at, miles, duration_seconds) values (gen_random_uuid(), now(), 2, 900) returning user_id"));
  expect(added).toEqual([{ user_id: "usr_alice" }]);
  const up = await db.as(alice, (q) => q("insert into privacy_settings (activity) values ('onlyMe') on conflict (user_id) do update set activity = excluded.activity returning activity"));
  expect(up).toEqual([{ activity: "onlyMe" }]);
});

test("a user cannot add a row in someone else's name", async () => {
  await expect(db.as(alice, (q) => q("insert into runs (id, user_id, ran_at, miles, duration_seconds) values (gen_random_uuid(),'usr_bob', now(), 1, 600)"))).rejects.toThrow(/row-level security/);
});

test("a user cannot log against someone else's habit", async () => {
  await expect(db.as(alice, (q) => q(`insert into habit_logs (id, habit_id, day) values (gen_random_uuid(), '${B}', '2026-12-02')`))).rejects.toThrow(/row-level security/);
});

test("a user cannot change or delete someone else's rows", async () => {
  const changed = await db.as(alice, (q) => q("update date_goals set name = 'Hacked' returning id"));
  const deleted = await db.as(alice, (q) => q("delete from habits where id = '" + B + "' returning id"));
  expect([changed, deleted]).toEqual([[], []]);
  expect(await db.admin("select name from date_goals")).toEqual([{ name: "Trip" }]);
});

test("invalid values are refused", async () => {
  await expect(db.as(alice, (q) => q("insert into date_goals (id, name, goal_date, target_kg) values (gen_random_uuid(),'x', now(), -5)"))).rejects.toThrow();
  await expect(db.as(alice, (q) => q("insert into habit_logs (id, habit_id, day) values (gen_random_uuid(), '" + A + "', 'tomorrow')"))).rejects.toThrow();
});

test("deleting my data removes only my rows", async () => {
  await db.as(alice, async (q) => {
    await q("select delete_my_data()");
    await q("reset role");
    expect(await q("select count(*)::int as n from habits where user_id = 'usr_alice'")).toEqual([{ n: 0 }]);
    expect(await q("select count(*)::int as n from runs where user_id = 'usr_alice'")).toEqual([{ n: 0 }]);
    expect(await q("select count(*)::int as n from habits where user_id = 'usr_bob'")).toEqual([{ n: 1 }]);
    expect(await q("select count(*)::int as n from date_goals where user_id = 'usr_bob'")).toEqual([{ n: 1 }]);
  });
  await expect(db.as("anon", (q) => q("select delete_my_data()"))).rejects.toThrow();
});
