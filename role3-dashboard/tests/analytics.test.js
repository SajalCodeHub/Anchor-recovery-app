import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { summarize, formatMetric, loadTrends } from "../src/analytics.js";

const demo = JSON.parse(
  readFileSync(new URL("../src/demo.json", import.meta.url), "utf8")
);

test("time intervals contain the expected number of periods", () => {
  assert.equal(demo.daily.length, 90);
  assert.equal(demo.weekly.length, 13);
  assert.equal(demo.monthly.length, 3);
});

test("recovery totals match the database records", () => {
  const totals = summarize(demo.monthly);

  assert.equal(totals.checkins, 90);
  assert.equal(totals.successes, 83);
  assert.equal(totals.relapses, 7);
  assert.equal(totals.panic, 30);
  assert.equal(totals.resolved, 20);
  assert.equal(totals.successRate, "92.22");
});

test("aggregation intervals preserve overall totals", () => {
  assert.deepEqual(summarize(demo.daily), summarize(demo.weekly));
  assert.deepEqual(summarize(demo.weekly), summarize(demo.monthly));
});

test("empty observations have no success percentage", () => {
  assert.equal(summarize([]).successRate, null);
});

test("missing measurements remain distinct from zero", () => {
  assert.equal(formatMetric(null), "Not recorded");
  assert.equal(formatMetric(0), "0.00");
});

test("analytics request uses the correct RPC parameters", async () => {
  const client = {
    async rpc(name, parameters) {
      assert.equal(name, "role3_recovery_trends");
      assert.deepEqual(parameters, {
        p_goal_id: "goal-1",
        p_start_date: "2026-09-01",
        p_end_date: "2026-10-01",
        p_granularity: "monthly",
        p_all_user_panic: true
      });

      return { data: demo.monthly, error: null };
    }
  };

  const rows = await loadTrends(client, {
    goalId: "goal-1",
    startDate: "2026-09-01",
    endDate: "2026-10-01",
    granularity: "monthly",
    allPanic: true
  });

  assert.equal(rows.length, 3);
});

test("invalid date range is rejected", async () => {
  await assert.rejects(
    loadTrends({}, {
      goalId: "goal-1",
      startDate: "2026-10-01",
      endDate: "2026-09-01",
      granularity: "daily"
    }),
    /valid goal and date range/
  );
});

test("database errors are propagated", async () => {
  const client = {
    async rpc() {
      return {
        data: null,
        error: { message: "Recovery goal unavailable." }
      };
    }
  };

  await assert.rejects(
    loadTrends(client, {
      goalId: "goal-1",
      startDate: "2026-09-01",
      endDate: "2026-10-01",
      granularity: "monthly"
    }),
    /Recovery goal unavailable/
  );
});
