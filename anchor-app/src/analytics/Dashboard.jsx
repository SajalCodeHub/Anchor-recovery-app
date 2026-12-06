import React, { useEffect, useState } from "react";
import { summarize, formatMetric, loadTrends, loadStressTrends } from "./analytics.js";
import "./styles.css";

function Metric({ label, value, detail }) {
  return (
    <article className="anchor-metric">
      <span>{label}</span>
      <strong>{value}</strong>
      <small>{detail}</small>
    </article>
  );
}

function TrendChart({ title, rows, field, maximum, unit = "", color }) {
  const width = 680;
  const height = 210;
  const left = 44;
  const right = 28;
  const top = 18;
  const bottom = 30;
  const plotWidth = width - left - right;
  const plotHeight = height - top - bottom;

  const points = rows.map((row, index) => ({
    date: row.period_start,
    value: row[field],
    x: left + (rows.length > 1
      ? index * plotWidth / (rows.length - 1)
      : plotWidth / 2),
    y: row[field] == null
      ? null
      : top + plotHeight * (1 - Number(row[field]) / maximum)
  }));

  const segments = [];
  let segment = [];

  for (const point of points) {
    if (point.y == null) {
      if (segment.length) segments.push(segment);
      segment = [];
    } else {
      segment.push(point);
    }
  }

  if (segment.length) segments.push(segment);

  return (
    <section className="anchor-panel">
      <h2>{title}</h2>

      {!points.some(point => point.y != null) ? (
        <p>No recorded observations.</p>
      ) : (
        <svg viewBox={`0 0 ${width} ${height}`} role="img" aria-label={title}>
          {[0, 0.25, 0.5, 0.75, 1].map(fraction => {
            const y = top + plotHeight * (1 - fraction);

            return (
              <g key={fraction}>
                <line
                  x1={left}
                  x2={width - right}
                  y1={y}
                  y2={y}
                  stroke="#dce5df"
                />
                <text x={left - 7} y={y + 4} textAnchor="end" fontSize="10">
                  {Number((maximum * fraction).toFixed(1))}{unit}
                </text>
              </g>
            );
          })}

          {segments.map((items, index) => (
            <polyline
              key={index}
              fill="none"
              stroke={color}
              strokeWidth="2.5"
              strokeLinejoin="round"
              points={items.map(p => `${p.x},${p.y}`).join(" ")}
            />
          ))}

          {points.filter(p => p.y != null).map(p => (
            <circle
              key={p.date}
              cx={p.x}
              cy={p.y}
              r={rows.length > 30 ? 2 : 4}
              fill={color}
            >
              <title>{p.date}: {p.value}{unit}</title>
            </circle>
          ))}

          {points.filter((p, index) =>
            index === 0 ||
            index === points.length - 1 ||
            index % Math.max(1, Math.ceil(points.length / 5)) === 0
          ).map(p => (
            <text
              key={p.date}
              x={p.x}
              y={height - 8}
              textAnchor="middle"
              fontSize="10"
            >
              {p.date.slice(5)}
            </text>
          ))}
        </svg>
      )}
    </section>
  );
}

function PanicOutcomes({ rows }) {
  const maximum = Math.max(1, ...rows.map(row => Number(row.panic_events)));

  return (
    <section className="anchor-panel">
      <h2>Panic-event outcomes</h2>
      <div className="anchor-legend">
        <span>Resolved</span>
        <span>Still struggling</span>
        <span>Contacted support</span>
        <span>Not recorded</span>
      </div>

      <div className="anchor-outcomes">
        {rows.map(row => (
          <div className="anchor-outcome" key={row.period_start}>
            <span>{row.period_start}</span>
            <div className="anchor-bar">
              {[
                ["resolved_events", "#82bca9"],
                ["still_struggling_events", "#d9ac73"],
                ["contacted_support_events", "#8c9ecb"],
                ["missing_outcome_events", "#c6cdca"]
              ].map(([field, color]) => (
                <div
                  key={field}
                  style={{
                    background: color,
                    width: `${100 * Number(row[field]) / maximum}%`
                  }}
                  title={`${field}: ${row[field]}`}
                />
              ))}
            </div>
            <strong>{row.panic_events}</strong>
          </div>
        ))}
      </div>
    </section>
  );
}

function defaultDateRange(timezone) {
  const parts = new Intl.DateTimeFormat("en-US", {
    timeZone: timezone,
    year: "numeric",
    month: "2-digit",
    day: "2-digit"
  }).formatToParts(new Date());

  const values = Object.fromEntries(
    parts.map(part => [part.type, part.value])
  );

  const today = new Date(Date.UTC(
    Number(values.year),
    Number(values.month) - 1,
    Number(values.day)
  ));

  const start = new Date(today);
  start.setUTCDate(start.getUTCDate() - 89);

  const end = new Date(today);
  end.setUTCDate(end.getUTCDate() + 1);

  return {
    start: start.toISOString().slice(0, 10),
    end: end.toISOString().slice(0, 10)
  };
}

function useAnalyticsRequest({
  client, userId, goalId, startDate, endDate,
  interval, scope, loader, refresh
}) {
  const key = JSON.stringify([
    userId, goalId, startDate, endDate, interval, scope
  ]);

  const [state, setState] = useState(null);

  useEffect(() => {
    if (!client || !userId || !goalId) return;

    let cancelled = false;
    let running = false;
    let controller = null;
    let timeout = null;

    async function run() {
      if (cancelled || running) return;

      running = true;
      controller = new AbortController();
      timeout = window.setTimeout(() => controller.abort(), 15000);

      setState(previous => ({
        key,
        rows: previous?.key === key ? previous.rows : null,
        error: "",
        loading: true
      }));

      try {
        const rows = await loader(client, {
          goalId,
          startDate,
          endDate,
          granularity: interval,
          allPanic: scope,
          allJournal: scope,
          signal: controller.signal
        });

        if (!cancelled) {
          setState({ key, rows, error: "", loading: false });
        }
      } catch (error) {
        if (!cancelled) {
          setState({
            key,
            rows: null,
            error: controller.signal.aborted
              ? "The analytics request timed out. Please refresh."
              : error.message || "Unable to load analytics.",
            loading: false
          });
        }
      } finally {
        running = false;
        window.clearTimeout(timeout);
      }
    }

    function refreshVisible() {
      if (document.visibilityState === "visible") run();
    }

    run();

    const timer = window.setInterval(refreshVisible, 30000);

    window.addEventListener("focus", refreshVisible);
    document.addEventListener("visibilitychange", refreshVisible);

    return () => {
      cancelled = true;
      window.clearInterval(timer);
      window.clearTimeout(timeout);
      controller?.abort();
      window.removeEventListener("focus", refreshVisible);
      document.removeEventListener("visibilitychange", refreshVisible);
    };
  }, [
    client, userId, goalId, startDate, endDate,
    interval, scope, loader, refresh, key
  ]);

  return state?.key === key
    ? state
    : {
        rows: null,
        error: "",
        loading: Boolean(client && userId && goalId)
      };
}

export default function Dashboard({
  client = null,
  goals = [],
  initialGoal = "",
  userId = null,
  timezone = "UTC"
}) {
  const [interval, setInterval] = useState("monthly");
  const [goalId, setGoalId] = useState(initialGoal);
  const [startDate, setStartDate] = useState(() => defaultDateRange(timezone).start);
  const [endDate, setEndDate] = useState(() => defaultDateRange(timezone).end);
  const [followToday, setFollowToday] = useState(true);
  const [allPanic, setAllPanic] = useState(false);
  const [allJournal, setAllJournal] = useState(false);
  const [refresh, setRefresh] = useState(0);

  useEffect(() => {
    setGoalId(initialGoal);
  }, [initialGoal]);

  useEffect(() => {
    if (!followToday) return;

    function updateRange() {
      const range = defaultDateRange(timezone);
      setStartDate(range.start);
      setEndDate(range.end);
    }

    updateRange();

    const timer = window.setInterval(updateRange, 30000);
    window.addEventListener("focus", updateRange);
    document.addEventListener("visibilitychange", updateRange);

    return () => {
      window.clearInterval(timer);
      window.removeEventListener("focus", updateRange);
      document.removeEventListener("visibilitychange", updateRange);
    };
  }, [timezone, followToday]);

  const recovery = useAnalyticsRequest({
    client, userId, goalId, startDate, endDate,
    interval, scope: allPanic, loader: loadTrends, refresh
  });

  const stress = useAnalyticsRequest({
    client, userId, goalId, startDate, endDate,
    interval, scope: allJournal, loader: loadStressTrends, refresh
  });

  const activeResult = recovery.rows !== null;
  const loading = recovery.loading;
  const error = recovery.error;
  const stressError = stress.error;

  const stressByPeriod = new Map(
    (stress.rows ?? []).map(row => [
      `${row.period_start}|${row.period_end_exclusive}`, row
    ])
  );

  const rows = (recovery.rows ?? []).map(row => ({
    ...row,
    ...stressByPeriod.get(
      `${row.period_start}|${row.period_end_exclusive}`
    )
  }));

  const totals = summarize(rows);

  const rangeLabel = rows.length
    ? `${interval} | ${rows[0].period_start} to ${rows[rows.length - 1].period_end_exclusive} (exclusive)`
    : "No observations for this date range.";

  function submit(event) {
    event.preventDefault();
    setRefresh(previous => previous + 1);
  }

  function resetDateRange() {
    const range = defaultDateRange(timezone);
    setStartDate(range.start);
    setEndDate(range.end);
    setFollowToday(true);
  }

  return (
    <section className="anchor-analytics">
      <header className="anchor-hero">
        <div className="anchor-brand">ANCHOR</div>
        <p className="anchor-eyebrow">RECOVERY INSIGHTS</p>
        <h1>Your recovery, over time.</h1>
        <p>Explore recovery history, urge patterns, panic events and journal stress.</p>

      </header>

      <form className="anchor-filters" onSubmit={submit}>
        {client && (
          <>
            <label>
              Recovery goal
              <select value={goalId} onChange={e => setGoalId(e.target.value)} required>
                <option value="">Select a goal</option>
                {goals.map(goal => (
                  <option key={goal.goal_id} value={goal.goal_id}>
                    {goal.goal_name}
                  </option>
                ))}
              </select>
            </label>

            <label>
              Start date
              <input type="date" value={startDate}
                onChange={e => { setFollowToday(false); setStartDate(e.target.value); }} required />
            </label>

            <label>
              End date (exclusive)
              <input type="date" value={endDate}
                onChange={e => { setFollowToday(false); setEndDate(e.target.value); }} required />
            </label>

            <label className="anchor-checkbox">
              <input type="checkbox" checked={allPanic}
                onChange={e => setAllPanic(e.target.checked)} />
              Include all my panic events
            </label>

            <label className="anchor-checkbox">
              <input type="checkbox" checked={allJournal}
                onChange={e => setAllJournal(e.target.checked)} />
              Include all my journal entries
            </label>
          </>
        )}

        <label>
          Time interval
          <select value={interval} onChange={e => setInterval(e.target.value)}>
            <option value="daily">Daily</option>
            <option value="weekly">Weekly</option>
            <option value="monthly">Monthly</option>
          </select>
        </label>

        {client && (
          <>
          <button type="button" onClick={resetDateRange}>Last 90 days</button>
          <button type="submit" disabled={loading}>
            {loading ? "Loading..." : "Refresh analytics"}
          </button>
          </>
        )}
      </form>

      <p className="anchor-range">
        {client
          ? activeResult
            ? rangeLabel
            : "Select a recovery goal and date range."
          : "Sign in to view recovery trends."}
      </p>

      {loading && <p role="status">Updating recovery trends...</p>}
      {error && <p className="anchor-error" role="alert">{error}</p>}

      <div className="anchor-metrics">
        <Metric
          label="Recorded success rate"
          value={totals.successRate == null ? "N/A" : `${totals.successRate}%`}
          detail="Based on recorded check-ins"
        />
        <Metric
          label="Successful check-ins"
          value={client && !activeResult ? "N/A" : totals.successes}
          detail="Recorded successes"
        />
        <Metric
          label="Relapse check-ins"
          value={client && !activeResult ? "N/A" : totals.relapses}
          detail="Recorded relapse events"
        />
        <Metric
          label="Panic events"
          value={client && !activeResult ? "N/A" : totals.panic}
          detail={client && !activeResult ? "Awaiting analytics" : `${totals.resolved} resolved`}
        />
      </div>

      <div className="anchor-charts">
        <TrendChart
          title="Recovery success"
          rows={rows}
          field="success_percentage"
          maximum={100}
          unit="%"
          color="#247e72"
        />
        <TrendChart
          title="Check-in urge intensity"
          rows={rows}
          field="average_checkin_urge"
          maximum={10}
          color="#b27838"
        />
        <TrendChart
          title="Panic-event urge intensity"
          rows={rows}
          field="average_panic_urge"
          maximum={10}
          color="#5c72aa"
        />
        <TrendChart
          title="Check-ins with positive urge levels"
          rows={rows}
          field="positive_urge_checkins"
          maximum={Math.max(1, ...rows.map(row => Number(row.positive_urge_checkins ?? 0)))}
          color="#247e72"
        />
        <TrendChart
          title="Panic-event frequency"
          rows={rows}
          field="panic_events"
          maximum={Math.max(1, ...rows.map(row => Number(row.panic_events ?? 0)))}
          color="#b27838"
        />
        {client && (
          stressError || stress.rows === null ? (
            <section className="anchor-panel">
              <h2>Journal stress levels</h2>
              <p role="status">
                {stressError
                  ? "Journal stress analytics is currently unavailable."
                  : "Loading journal stress levels..."}
              </p>
            </section>
          ) : (
            <TrendChart
              title="Journal stress levels"
              rows={stress.rows}
              field="average_stress"
              maximum={10}
              color="#8864a0"
            />
          )
        )}

        <PanicOutcomes rows={rows} />
      </div>

      <section className="anchor-panel">
        <h2>Recovery history</h2>
        <p>{client && !activeResult ? "Recovery history is not available yet." : `${totals.missing} unrecorded calendar dates. Missing check-ins are not classified as relapses.`}</p>

        <div className="anchor-table-wrap">
          <table>
            <thead>
              <tr>
                <th>Period</th>
                <th>Check-ins</th>
                <th>Successes</th>
                <th>Relapses</th>
                <th>Success rate</th>
                <th>Check-ins with urges</th>
                <th>Average urge</th>
                <th>Panic events</th>
                {client && <th>Journal entries</th>}
                {client && <th>Average stress</th>}
                {client && <th>Stress range</th>}
              </tr>
            </thead>
            <tbody>
              {rows.map(row => (
                <tr key={row.period_start}>
                  <td>{row.period_start}</td>
                  <td>{row.recorded_checkins}</td>
                  <td>{row.successful_checkins}</td>
                  <td>{row.relapse_checkins}</td>
                  <td>{formatMetric(row.success_percentage, "%")}</td>
                  <td>{row.positive_urge_checkins}</td>
                  <td>{formatMetric(row.average_checkin_urge)}</td>
                  <td>{row.panic_events}</td>
                  {client && <td>{row.journal_entries ?? "Unavailable"}</td>}
                  {client && <td>{row.journal_entries == null ? "Unavailable" : formatMetric(row.average_stress)}</td>}
                  {client && (
                    <td>
                      {row.journal_entries == null ? "Unavailable" : row.minimum_stress == null
                        ? "Not recorded"
                        : `${row.minimum_stress} - ${row.maximum_stress}`}
                    </td>
                  )}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </section>

      <footer>ANCHOR | Recovery Analytics</footer>
    </section>
  );
}
