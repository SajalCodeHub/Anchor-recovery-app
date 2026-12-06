// Role 5: Trigger Journal & Search.
// Reads/writes public.journal_entries (RLS: owner only) and searches with
// the search_journal() RPC (full-text, runs under the caller's RLS).
import { useEffect, useState } from 'react'
import { supabase } from '../supabaseClient'
import './role5.css'

const today = () => new Date().toLocaleDateString('en-CA') // YYYY-MM-DD, local
const EMPTY = {
  id: null, entry_date: today(), title: '', body: '', stress_level: 5,
  trigger_category_id: '', goal_id: '', tags: '', location: '', coping: '', urge_resisted: '',
}

// search_journal() wraps matches in <mark>…</mark>. Render them as React
// elements (never as HTML) so journal text can't inject markup.
function Snippet({ text }) {
  if (!text) return null
  return text.split(/(<mark>.*?<\/mark>)/g).map((part, i) =>
    part.startsWith('<mark>') ? <mark key={i}>{part.slice(6, -7)}</mark> : <span key={i}>{part}</span>)
}

function toForm(e) {
  const d = e.details || {}
  return {
    id: e.id, entry_date: e.entry_date, title: e.title || '', body: e.body,
    stress_level: e.stress_level ?? '', original_details: d, trigger_category_id: e.trigger_category_id ?? '',
    goal_id: e.goal_id ?? '', tags: (e.tags || []).join(', '), location: d.location || '',
    coping: (d.coping_used || []).join(', '),
    urge_resisted: d.urge_resisted === true ? 'yes' : d.urge_resisted === false ? 'no' : '',
  }
}

const splitList = (s) => s.split(',').map((t) => t.trim()).filter(Boolean)

export default function JournalPage() {
  const [categories, setCategories] = useState([])
  const [goals, setGoals] = useState([])
  const [results, setResults] = useState([])
  const [loading, setLoading] = useState(true)
  const [filters, setFilters] = useState({ q: '', from: '', to: '', category: '', tag: '' })
  const [form, setForm] = useState(null) // null = list view; object = editing
  const [msg, setMsg] = useState({ type: '', text: '' })

  const catName = (id) => categories.find((c) => c.id === id)?.name

  useEffect(() => {
    Promise.all([
      supabase.from('trigger_categories').select('id, name').order('id'),
      supabase.from('recovery_goals').select('goal_id, goal_name').eq('is_active', true).order('goal_name'),
    ]).then(([c, g]) => {
      setCategories(c.data || [])
      setGoals(g.data || [])
    })
    search()
  }, []) // eslint-disable-line react-hooks/exhaustive-deps

  async function search(e, f = filters) {
    e?.preventDefault()
    setLoading(true)
    const { data, error } = await supabase.rpc('search_journal', {
      q: f.q || null,
      from_date: f.from || null,
      to_date: f.to || null,
      category_id: f.category ? Number(f.category) : null,
      tag: f.tag.trim() || null,
    })
    setLoading(false)
    if (error) return setMsg({ type: 'error', text: 'Could not load your journal. Please try again.' })
    setResults(data || [])
  }

  function clearFilters() {
    const f = { q: '', from: '', to: '', category: '', tag: '' }
    setFilters(f)
    search(null, f)
  }

  async function openEntry(id) {
    setMsg({ type: '', text: '' })
    const { data, error } = await supabase.from('journal_entries').select('*').eq('id', id).single()
    if (error) return setMsg({ type: 'error', text: 'Could not open that entry.' })
    setForm(toForm(data))
  }

  async function save(e) {
    e.preventDefault()
    setMsg({ type: '', text: '' })
    if (!form.body.trim()) return setMsg({ type: 'error', text: 'Write at least a few words about what happened.' })

    const details = { ...(form.original_details || {}) }
    if (form.location.trim()) details.location = form.location.trim()
    else delete details.location
    if (form.coping.trim()) details.coping_used = splitList(form.coping)
    else delete details.coping_used
    if (form.urge_resisted) details.urge_resisted = form.urge_resisted === 'yes'
    else delete details.urge_resisted

    const row = {
      entry_date: form.entry_date || today(),
      title: form.title.trim() || null,
      body: form.body.trim(),
      stress_level: form.stress_level === '' ? null : Number(form.stress_level),
      trigger_category_id: form.trigger_category_id ? Number(form.trigger_category_id) : null,
      goal_id: form.goal_id || null,
      tags: splitList(form.tags).map((t) => t.toLowerCase()),
      details,
    }
    // user_id is not sent: the database fills it from the signed-in user.
    const { error } = form.id
      ? await supabase.from('journal_entries').update(row).eq('id', form.id)
      : await supabase.from('journal_entries').insert(row)
    if (error) return setMsg({ type: 'error', text: `Could not save: ${error.message}` })

    setForm(null)
    setMsg({ type: 'ok', text: form.id ? 'Entry updated.' : 'Entry saved. Only you can see it.' })
    search()
  }

  async function remove() {
    if (!form?.id) return
    const { error } = await supabase.from('journal_entries').delete().eq('id', form.id)
    if (error) return setMsg({ type: 'error', text: 'Could not delete that entry.' })
    setForm(null)
    setMsg({ type: 'ok', text: 'Entry deleted.' })
    search()
  }

  const set = (k) => (e) => setForm({ ...form, [k]: e.target.value })
  const setF = (k) => (e) => setFilters({ ...filters, [k]: e.target.value })

  // ---------- Entry form ----------
  if (form) {
    return (
      <section className="r5">
        <header className="r5-head">
          <h1>{form.id ? 'Edit entry' : 'New journal entry'}</h1>
          <button className="link" onClick={() => setForm(null)}>Back to journal</button>
        </header>
        <form onSubmit={save} className="r5-card">
          <div className="r5-row">
            <label>Date
              <input type="date" value={form.entry_date} max={today()} onChange={set('entry_date')} />
            </label>
            <label>Title <small>(optional)</small>
              <input value={form.title} onChange={set('title')} maxLength={150} placeholder="e.g. Craving after work" />
            </label>
          </div>
          <label>What happened?
            <textarea value={form.body} onChange={set('body')} rows={6} maxLength={10000}
              placeholder="What triggered the urge, how you felt, what you did…" />
          </label>
          <label>Stress level: <strong>{form.stress_level === "" ? "Not recorded" : `${form.stress_level} / 10`}</strong>
            <input type="range" min="0" max="10" value={form.stress_level === '' ? 5 : form.stress_level} onChange={set('stress_level')} />
            <button type="button" className="link" onClick={() => setForm(previous => ({ ...previous, stress_level: '' }))}>Not recorded</button>
          </label>
          <div className="r5-row">
            <label>Trigger
              <select value={form.trigger_category_id} onChange={set('trigger_category_id')}>
                <option value="">Not sure / none</option>
                {categories.map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}
              </select>
            </label>
            <label>Recovery goal <small>(optional)</small>
              <select value={form.goal_id} onChange={set('goal_id')}>
                <option value="">None</option>
                {goals.map((g) => <option key={g.goal_id} value={g.goal_id}>{g.goal_name}</option>)}
              </select>
            </label>
          </div>
          <div className="r5-row">
            <label>Where were you? <small>(optional)</small>
              <input value={form.location} onChange={set('location')} placeholder="e.g. home, work, car" />
            </label>
            <label>Did you resist the urge?
              <select value={form.urge_resisted} onChange={set('urge_resisted')}>
                <option value="">Skip</option>
                <option value="yes">Yes</option>
                <option value="no">No</option>
              </select>
            </label>
          </div>
          <label>What helped? <small>(comma separated, optional)</small>
            <input value={form.coping} onChange={set('coping')} placeholder="e.g. called a friend, went for a walk" />
          </label>
          <label>Tags <small>(comma separated, optional)</small>
            <input value={form.tags} onChange={set('tags')} placeholder="e.g. work, weekend" />
          </label>
          <div className="r5-actions">
            <button className="primary">{form.id ? 'Save changes' : 'Save entry'}</button>
            {form.id && <button type="button" className="danger" onClick={remove}>Delete entry</button>}
          </div>
          {msg.text && <p className={`msg ${msg.type}`} role="alert">{msg.text}</p>}
        </form>
      </section>
    )
  }

  // ---------- List + search ----------
  return (
    <section className="r5">
      <header className="r5-head">
        <div>
          <h1>Trigger journal</h1>
          <p className="r5-sub">Private to you. Nobody else, including other users, can read these entries.</p>
        </div>
        <button className="primary" onClick={() => { setMsg({ type: '', text: '' }); setForm({ ...EMPTY, entry_date: today() }) }}>
          + New entry
        </button>
      </header>

      <form className="r5-card r5-search" onSubmit={search}>
        <label className="r5-q">Search your entries
          <input type="search" value={filters.q} onChange={setF('q')}
            placeholder='Try: craving, "after work", stress -family' />
        </label>
        <div className="r5-row r5-row4">
          <label>From <input type="date" value={filters.from} onChange={setF('from')} /></label>
          <label>To <input type="date" value={filters.to} onChange={setF('to')} /></label>
          <label>Trigger
            <select value={filters.category} onChange={setF('category')}>
              <option value="">All</option>
              {categories.map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}
            </select>
          </label>
          <label>Tag <input value={filters.tag} onChange={setF('tag')} placeholder="e.g. work" /></label>
        </div>
        <div className="r5-actions">
          <button className="primary">Search</button>
          <button type="button" className="link" onClick={clearFilters}>Clear</button>
        </div>
      </form>

      {msg.text && <p className={`msg ${msg.type}`} role="status">{msg.text}</p>}

      {loading ? <p>Loading…</p> : results.length === 0 ? (
        <p className="r5-empty">
          {filters.q || filters.from || filters.to || filters.category || filters.tag
            ? 'No entries match that search.' : 'No entries yet. Writing down what triggers an urge is a good first step.'}
        </p>
      ) : (
        <ul className="r5-list">
          {results.map((r) => (
            <li key={r.id}>
              <button className="r5-entry" onClick={() => openEntry(r.id)}>
                <span className="r5-meta">
                  <time>{new Date(r.entry_date + 'T00:00').toLocaleDateString(undefined, { month: 'short', day: 'numeric', year: 'numeric' })}</time>
                  {catName(r.trigger_category_id) && <span className="r5-pill">{catName(r.trigger_category_id)}</span>}
                  {r.stress_level != null && (
                    <span className={`r5-stress s${Math.min(2, Math.floor(r.stress_level / 4))}`}>Stress {r.stress_level}/10</span>
                  )}
                </span>
                <strong>{r.title || 'Untitled entry'}</strong>
                <span className="r5-snippet"><Snippet text={r.snippet} /></span>
                {r.tags?.length > 0 && <span className="r5-tags">{r.tags.map((t) => <span key={t}>#{t}</span>)}</span>}
              </button>
            </li>
          ))}
        </ul>
      )}
    </section>
  )
}
