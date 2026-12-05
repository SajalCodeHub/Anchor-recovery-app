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

export function validateAnalyticsOptions(options) {
  const { goalId, startDate, endDate, granularity } = options;
  const validDate = value => {
    if (typeof value !== "string" ||
        !/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;

    const parsed = new Date(`${value}T00:00:00Z`);

    return Number.isFinite(parsed.getTime()) &&
      parsed.toISOString().slice(0, 10) === value;
  };

  if (!goalId || !validDate(startDate) || !validDate(endDate) ||
      endDate <= startDate ||
      startDate < "2000-01-01" ||
      endDate > "2100-01-01" ||
      (Date.parse(endDate) - Date.parse(startDate)) / 86400000 > 731) {
    throw new Error("Select a valid goal and date range of up to 731 days.");
  }

  if (!["daily", "weekly", "monthly"].includes(granularity)) {
    throw new Error("Invalid time interval.");
  }
}

export async function loadTrends(client, options) {
  const {
    goalId,
    startDate,
    endDate,
    granularity,
    allPanic = false
  } = options;

  validateAnalyticsOptions(options);

  const request = client.rpc(
    "role3_recovery_trends",
    {
      p_goal_id: goalId,
      p_start_date: startDate,
      p_end_date: endDate,
      p_granularity: granularity,
      p_all_user_panic: Boolean(allPanic)
    }
  );

  const { data, error } = await (
    options.signal ? request.abortSignal(options.signal) : request
  );

  if (error) throw new Error(error.message);
  if (!Array.isArray(data)) throw new Error("Invalid analytics response.");

  return data;
}


export async function loadStressTrends(client, options) {
  validateAnalyticsOptions(options);
  const {
    goalId,
    startDate,
    endDate,
    granularity,
    allJournal = false
  } = options;

  const request = client.rpc(
    "role3_journal_stress",
    {
      p_goal_id: goalId,
      p_start_date: startDate,
      p_end_date: endDate,
      p_granularity: granularity,
      p_all_user_journal: Boolean(allJournal)
    }
  );

  const { data, error } = await (
    options.signal ? request.abortSignal(options.signal) : request
  );

  if (error) throw new Error(error.message);
  if (!Array.isArray(data)) {
    throw new Error("Invalid stress analytics response.");
  }

  return data;
}
