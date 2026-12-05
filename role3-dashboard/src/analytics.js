export function summarize(rows) {
  const totals = rows.reduce((result, row) => {
    result.checkins += Number(row.recorded_checkins ?? 0);
    result.successes += Number(row.successful_checkins ?? 0);
    result.relapses += Number(row.relapse_checkins ?? 0);
    result.panic += Number(row.panic_events ?? 0);
    result.resolved += Number(row.resolved_events ?? 0);
    result.urges += Number(row.positive_urge_checkins ?? 0);
    result.missing += Number(row.unrecorded_days ?? 0);
    return result;
  }, {
    checkins: 0,
    successes: 0,
    relapses: 0,
    panic: 0,
    resolved: 0,
    urges: 0,
    missing: 0
  });

  return {
    ...totals,
    successRate: totals.checkins
      ? (100 * totals.successes / totals.checkins).toFixed(2)
      : null
  };
}

export function formatMetric(value, suffix = "") {
  return value == null
    ? "Not recorded"
    : `${Number(value).toFixed(2)}${suffix}`;
}

export async function loadTrends(client, options) {
  const {
    goalId,
    startDate,
    endDate,
    granularity,
    allPanic = false
  } = options;

  if (!goalId || !startDate || !endDate || endDate <= startDate) {
    throw new Error("Select a valid goal and date range.");
  }

  if (!["daily", "weekly", "monthly"].includes(granularity)) {
    throw new Error("Invalid time interval.");
  }

  const { data, error } = await client.rpc(
    "role3_recovery_trends",
    {
      p_goal_id: goalId,
      p_start_date: startDate,
      p_end_date: endDate,
      p_granularity: granularity,
      p_all_user_panic: Boolean(allPanic)
    }
  );

  if (error) throw new Error(error.message);
  if (!Array.isArray(data)) throw new Error("Invalid analytics response.");

  return data;
}
