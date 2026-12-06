// Role 5: Anonymous Support Feed.
// Reads feed_timeline / feed_reply_list (handles only, never user ids) and
// writes feed_posts, feed_replies, feed_reactions, feed_reports as the
// user's own pseudonym (my_pseudonym_id RPC). RLS enforces all of it.
import { useEffect, useState } from 'react'
import { supabase } from '../supabaseClient'
import './role5.css'

const REACTIONS = [
  { key: 'support', label: 'Support', icon: '🤝' },
  { key: 'strength', label: 'Strength', icon: '💪' },
  { key: 'proud', label: 'Proud of you', icon: '🌟' },
]
const REPORT_REASONS = [
  { key: 'crisis', label: 'This person may be in crisis' },
  { key: 'harmful', label: 'Harmful or unkind' },
  { key: 'identifying_info', label: 'Shares identifying information' },
  { key: 'spam', label: 'Spam' },
]

const when = (ts) => new Date(ts).toLocaleString(undefined, { month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' })

export default function FeedPage() {
  const [me, setMe] = useState(null) // { id, handle }
  const [posts, setPosts] = useState([])
  const [loading, setLoading] = useState(true)
  const [draft, setDraft] = useState('')
  const [open, setOpen] = useState(null) // post id with replies expanded
  const [replies, setReplies] = useState([])
  const [replyDraft, setReplyDraft] = useState('')
  const [reporting, setReporting] = useState(null)
  const [msg, setMsg] = useState({ type: '', text: '' })

  useEffect(() => {
    (async () => {
      // pseudonyms RLS returns only the caller's own row (Kenny's file 01).
      let { data } = await supabase.from('pseudonyms').select('id, handle').maybeSingle()
      if (!data) {
        await supabase.rpc('ensure_profile')
        ;({ data } = await supabase.from('pseudonyms').select('id, handle').maybeSingle())
      }
      setMe(data)
      load()
    })()
  }, []) // eslint-disable-line react-hooks/exhaustive-deps

  async function load() {
    const { data, error } = await supabase.from('feed_timeline').select('*')
      .order('created_at', { ascending: false }).limit(50)
    setLoading(false)
    if (error) return setMsg({ type: 'error', text: 'Could not load the community feed.' })
    setPosts(data || [])
  }

  async function post(e) {
    e.preventDefault()
    setMsg({ type: '', text: '' })
    if (!me?.id || !draft.trim()) return
    const { error } = await supabase.from('feed_posts').insert({ author_id: me.id, body: draft.trim() })
    if (error) return setMsg({ type: 'error', text: `Could not post: ${error.message}` })
    setDraft('')
    load()
  }

  async function toggleReaction(p, key) {
    if (!me?.id) return
    const has = p.my_reactions?.includes(key)
    const { error } = has
      ? await supabase.from('feed_reactions').delete()
          .match({ post_id: p.id, pseudonym_id: me.id, reaction: key })
      : await supabase.from('feed_reactions').insert({ post_id: p.id, pseudonym_id: me.id, reaction: key })
    if (error) return setMsg({ type: 'error', text: 'Could not save your reaction.' })
    load()
  }

  async function toggleReplies(id) {
    if (open === id) return setOpen(null)
    setOpen(id); setReplyDraft(''); setReplies([])
    const { data } = await supabase.from('feed_reply_list').select('*').eq('post_id', id).order('created_at')
    setReplies(data || [])
  }

  async function reply(e) {
    e.preventDefault()
    if (!me?.id || !replyDraft.trim()) return
    const { error } = await supabase.from('feed_replies').insert({ post_id: open, author_id: me.id, body: replyDraft.trim() })
    if (error) return setMsg({ type: 'error', text: `Could not reply: ${error.message}` })
    setReplyDraft('')
    const { data } = await supabase.from('feed_reply_list').select('*').eq('post_id', open).order('created_at')
    setReplies(data || [])
    load()
  }

  async function removePost(id) {
    const { error } = await supabase.from('feed_posts').delete().eq('id', id)
    if (error) return setMsg({ type: 'error', text: 'Could not delete that post.' })
    if (open === id) setOpen(null)
    load()
  }

  async function report(postId, reason) {
    if (!me?.id) return
    const { error } = await supabase.from('feed_reports').insert({ post_id: postId, reporter_id: me.id, reason })
    setReporting(null)
    if (error?.code === '23505') return setMsg({ type: 'ok', text: 'You already reported this post. Thank you.' })
    if (error) return setMsg({ type: 'error', text: 'Could not send the report.' })
    setMsg({
      type: 'ok',
      text: reason === 'crisis'
        ? 'Thank you. The team will review it. If someone is in danger, they can call or text 988 (US), or call SAMHSA at 1-800-662-4357.'
        : 'Thank you. The team will review this post.',
    })
  }

  return (
    <section className="r5">
      <header className="r5-head">
        <div>
          <h1>Community</h1>
          <p className="r5-sub">
            You post as <strong>{me?.handle || '…'}</strong>. Nobody can see your email or link this name to your account.
            {' '}<a href="#/profile">Change your public name</a>
          </p>
        </div>
      </header>

      <form className="r5-card" onSubmit={post}>
        <label>Share a win, ask for encouragement, or cheer someone on
          <textarea value={draft} onChange={(e) => setDraft(e.target.value)} rows={3} maxLength={1000}
            placeholder="e.g. Two weeks today. Evenings are still the hardest part." />
          <small>{draft.length}/1000 · Please don't include names, places or other details that could identify you.</small>
        </label>
        <button className="primary" disabled={!me || !draft.trim()}>Post anonymously</button>
      </form>

      {msg.text && <p className={`msg ${msg.type}`} role="status">{msg.text}</p>}

      {loading ? <p>Loading…</p> : posts.length === 0 ? (
        <p className="r5-empty">No posts yet. Be the first to share some encouragement.</p>
      ) : (
        <ul className="r5-list">
          {posts.map((p) => (
            <li key={p.id} className="r5-card r5-post">
              <div className="r5-meta">
                <strong className="r5-handle">{p.author_handle}{p.is_mine && <span className="r5-pill">You</span>}</strong>
                <time>{when(p.created_at)}</time>
              </div>
              <p className="r5-body">{p.body}</p>
              <div className="r5-reacts">
                {REACTIONS.map((r) => {
                  const count = p[`${r.key}_count`]
                  const mine = p.my_reactions?.includes(r.key)
                  return (
                    <button key={r.key} className={`r5-react${mine ? ' on' : ''}`} aria-pressed={mine}
                      onClick={() => toggleReaction(p, r.key)} title={r.label}>
                      <span aria-hidden="true">{r.icon}</span> {r.label}{count > 0 && <b>{count}</b>}
                    </button>
                  )
                })}
                <button className="link" onClick={() => toggleReplies(p.id)}>
                  {open === p.id ? 'Hide replies' : `Replies (${p.reply_count})`}
                </button>
                {p.is_mine
                  ? <button className="link r5-quiet" onClick={() => removePost(p.id)}>Delete</button>
                  : <button className="link r5-quiet" onClick={() => setReporting(reporting === p.id ? null : p.id)}>Report</button>}
              </div>

              {reporting === p.id && (
                <div className="r5-report">
                  <span>Why are you reporting this?</span>
                  {REPORT_REASONS.map((r) => (
                    <button key={r.key} className="r5-react" onClick={() => report(p.id, r.key)}>{r.label}</button>
                  ))}
                </div>
              )}

              {open === p.id && (
                <div className="r5-replies">
                  {replies.map((r) => (
                    <div key={r.id} className="r5-reply">
                      <div className="r5-meta"><strong>{r.author_handle}</strong><time>{when(r.created_at)}</time></div>
                      <p>{r.body}</p>
                    </div>
                  ))}
                  <form onSubmit={reply} className="r5-replyform">
                    <input value={replyDraft} onChange={(e) => setReplyDraft(e.target.value)} maxLength={500}
                      placeholder="Write a kind reply…" aria-label="Reply" />
                    <button className="primary" disabled={!replyDraft.trim()}>Reply</button>
                  </form>
                </div>
              )}
            </li>
          ))}
        </ul>
      )}
    </section>
  )
}
