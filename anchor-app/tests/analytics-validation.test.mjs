import test from "node:test";
import assert from "node:assert/strict";

import {
  validateAnalyticsOptions,
  loadTrends,
  loadStressTrends,
  formatMetric
} from "../src/analytics/analytics.js";

const valid = {
  goalId: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
  startDate: "2026-11-01",
  endDate: "2026-12-01",
  granularity: "daily"
};

test("supported aggregation intervals are accepted", () => {
  for (const granularity of ["daily", "weekly", "monthly"]) {
    assert.doesNotThrow(() =>
      validateAnalyticsOptions({ ...valid, granularity })
    );
  }
});

test("invalid aggregation intervals are rejected", () => {
  assert.throws(() =>
    validateAnalyticsOptions({ ...valid, granularity: "yearly" })
  );
});

test("invalid calendar dates are rejected", () => {
  assert.throws(() =>
    validateAnalyticsOptions({
      ...valid,
      startDate: "2026-02-30"
    })
  );
});

test("valid leap-day dates are accepted", () => {
  assert.doesNotThrow(() =>
    validateAnalyticsOptions({
      ...valid,
      startDate: "2024-02-29",
      endDate: "2024-03-01"
    })
  );
});

test("empty and reversed date ranges are rejected", () => {
  for (const startDate of ["", "2026-12-01", "2026-12-02"]) {
    assert.throws(() =>
      validateAnalyticsOptions({ ...valid, startDate })
    );
  }
});

test("date ranges exceeding 731 days are rejected", () => {
  assert.throws(() =>
    validateAnalyticsOptions({
      ...valid,
      startDate: "2020-01-01"
    })
  );
});

test("unsupported calendar boundaries are rejected", () => {
  assert.throws(() =>
    validateAnalyticsOptions({
      ...valid,
      startDate: "1999-12-31"
    })
  );

  assert.throws(() =>
    validateAnalyticsOptions({
      ...valid,
      startDate: "2099-12-31",
      endDate: "2100-01-02"
    })
  );
});

test("recovery requests reject invalid parameters before RPC", async () => {
  await assert.rejects(
    () => loadTrends(null, { ...valid, goalId: "" }),
    /Select a valid goal/
  );
});

test("stress requests reject invalid parameters before RPC", async () => {
  await assert.rejects(
    () => loadStressTrends(null, { ...valid, goalId: "" }),
    /Select a valid goal/
  );
});

test("missing stress measurements differ from zero", () => {
  assert.equal(formatMetric(null), "Not recorded");
  assert.equal(formatMetric(0), "0.00");
});
