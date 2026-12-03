import React, { useEffect, useState } from "react";
import { summarize, formatMetric, loadTrends } from "./analytics.js";
import demo from "./demo.json";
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
  const [allPanic, setAllPanic] = useState(false);
  const [result, setResult] = useState(null);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState("");

  useEffect(() => {
    setResult(null);
    setError("");
    setGoalId(initialGoal);
  }, [client, userId, initialGoal]);

  const rows = client
    ? (result && result.userId === userId ? result.rows : [])
    : demo[interval];

  const totals = summarize(rows);

  async function submit(event) {
    event.preventDefault();
    setResult(null);
    setError("");
    setLoading(true);

    try {
      if (!userId) throw new Error("Sign in to view recovery trends.");

      const data = await loadTrends(client, {
        goalId,
        startDate,
        endDate,
        granularity: interval,
        allPanic
      });

      setResult({
        userId,
        rows: data,
        label: `${interval} | ${startDate} to ${endDate} (exclusive)`
      });
    } catch (err) {
      setError(err.message);
    } finally {
      setLoading(false);
    }
  }

  return (
    <section className="anchor-analytics">
      <header className="anchor-hero">
        <div className="anchor-brand">ANCHOR</div>
        <p className="anchor-eyebrow">RECOVERY INSIGHTS</p>
        <h1>Your recovery, over time.</h1>
        <p>Explore recovery history, urge patterns and panic-event trends.</p>
        {!client && <span className="anchor-demo">Synthetic demonstration data</span>}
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
                onChange={e => setStartDate(e.target.value)} required />
            </label>

            <label>
              End date (exclusive)
              <input type="date" value={endDate}
                onChange={e => setEndDate(e.target.value)} required />
            </label>

            <label className="anchor-checkbox">
              <input type="checkbox" checked={allPanic}
                onChange={e => setAllPanic(e.target.checked)} />
              Include all my panic events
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
          <button type="submit" disabled={loading}>
            {loading ? "Loading..." : "Load analytics"}
          </button>
        )}
      </form>

      <p className="anchor-range">
        {client
          ? result && result.userId === userId
            ? result.label
            : "Select a recovery goal and date range."
          : "September 1 - November 29, 2026"}
      </p>

      {error && <p className="anchor-error" role="alert">{error}</p>}

      <div className="anchor-metrics">
        <Metric
          label="Recorded success rate"
          value={totals.successRate == null ? "N/A" : `${totals.successRate}%`}
          detail="Based on recorded check-ins"
        />
        <Metric
          label="Successful check-ins"
          value={client && !result ? "N/A" : totals.successes}
          detail="Recorded successes"
        />
        <Metric
          label="Relapse check-ins"
          value={client && !result ? "N/A" : totals.relapses}
          detail="Recorded relapse events"
        />
        <Metric
          label="Panic events"
          value={client && !result ? "N/A" : totals.panic}
          detail={client && !result ? "Load analytics first" : `${totals.resolved} resolved`}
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
          title="Urge frequency"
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
        <PanicOutcomes rows={rows} />
      </div>

      <section className="anchor-panel">
        <h2>Recovery history</h2>
        <p>{client && !result ? "Load analytics to view recovery history." : `${totals.missing} unrecorded calendar dates. Missing check-ins are not classified as relapses.`}</p>

        <div className="anchor-table-wrap">
          <table>
            <thead>
              <tr>
                <th>Period</th>
                <th>Check-ins</th>
                <th>Successes</th>
                <th>Relapses</th>
                <th>Success rate</th>
                <th>Positive urges</th>
                <th>Average urge</th>
                <th>Panic events</th>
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
