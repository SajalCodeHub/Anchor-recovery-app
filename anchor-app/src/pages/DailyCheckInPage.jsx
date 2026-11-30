
import { useEffect, useState } from 'react'
import { supabase } from '../supabaseClient'

function getLocalDate(timezone) {
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone: timezone,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(new Date())

  const values = Object.fromEntries(
    parts.map(({ type, value }) => [type, value])
  )

  return `${values.year}-${values.month}-${values.day}`
}

export default function DailyCheckInPage() {
  const [goals, setGoals] = useState([])
  const [selectedGoal, setSelectedGoal] = useState('')
  const [status, setStatus] = useState('success')
  const [urgeLevel, setUrgeLevel] = useState('')
  const [today, setToday] = useState('')
  const [loading, setLoading] = useState(true)
  const [saving, setSaving] = useState(false)
  const [message, setMessage] = useState('')
  const [error, setError] = useState('')

  useEffect(() => {
    let active = true

    async function loadData() {
      try {
        const { data: authData, error: authError } =
          await supabase.auth.getUser()

        if (authError) throw authError
        if (!authData.user) {
          throw new Error('Please log in first.')
        }

        const { data: profile, error: profileError } =
          await supabase
            .from('profiles')
            .select('timezone')
            .eq('id', authData.user.id)
            .single()

        if (profileError) throw profileError

        const localDate = getLocalDate(profile.timezone)

        const { data: goalData, error: goalError } =
          await supabase
            .from('recovery_goals')
            .select('goal_id, goal_name')
            .eq('is_active', true)
            .order('created_at', { ascending: true })

        if (goalError) throw goalError

        if (active) {
          setToday(localDate)
          setGoals(goalData || [])
          if (goalData?.length) {
            setSelectedGoal(goalData[0].goal_id)
          }
        }
      } catch (err) {
        if (active) setError(err.message)
      } finally {
        if (active) setLoading(false)
      }
    }

    loadData()

    return () => {
      active = false
    }
  }, [])

  async function handleSubmit(event) {
    event.preventDefault()
    setError('')
    setMessage('')

    if (!selectedGoal || !today) {
      setError('Please select a recovery goal.')
      return
    }

    const parsedUrge =
      urgeLevel === '' ? null : Number(urgeLevel)

    if (
      parsedUrge !== null &&
      (!Number.isInteger(parsedUrge) ||
        parsedUrge < 0 ||
        parsedUrge > 10)
    ) {
      setError('Urge level must be between 0 and 10.')
      return
    }

    setSaving(true)

    try {
      const { error: saveError } = await supabase
        .from('daily_checkins')
        .upsert(
          {
            goal_id: selectedGoal,
            checkin_date: today,
            status,
            urge_level: parsedUrge,
          },
          { onConflict: 'goal_id,checkin_date' }
        )

      if (saveError) throw saveError

      setMessage('Your daily check-in was saved successfully!')
    } catch (err) {
      setError(err.message)
    } finally {
      setSaving(false)
    }
  }

  if (loading) {
    return <p>Loading daily check-in...</p>
  }

  return (
    <main className="checkin-page">
      <h1>Daily Check-In</h1>
      <p>Track your recovery progress, one day at a time.</p>

      {error && <p role="alert">{error}</p>}

      {goals.length === 0 ? (
        <p>No active recovery goals found.</p>
      ) : (
        <form onSubmit={handleSubmit}>
          <p>Check-in date: {today}</p>

          <label htmlFor="goal">Recovery Goal</label>
          <select
            id="goal"
            value={selectedGoal}
            onChange={(event) => {
              setSelectedGoal(event.target.value)
              setMessage('')
            }}
            required
          >
            {goals.map((goal) => (
              <option key={goal.goal_id} value={goal.goal_id}>
                {goal.goal_name}
              </option>
            ))}
          </select>

          <fieldset>
            <legend>How did today go?</legend>

            <label>
              <input
                type="radio"
                name="checkinStatus"
                value="success"
                checked={status === 'success'}
                onChange={() => setStatus('success')}
              />
              Success
            </label>

            <label>
              <input
                type="radio"
                name="checkinStatus"
                value="relapse"
                checked={status === 'relapse'}
                onChange={() => setStatus('relapse')}
              />
              Relapse
            </label>
          </fieldset>

          <label htmlFor="urge">
            Urge Level (optional, 0–10)
          </label>
          <input
            id="urge"
            type="number"
            min="0"
            max="10"
            step="1"
            value={urgeLevel}
            onChange={(event) => setUrgeLevel(event.target.value)}
          />

          <button type="submit" disabled={saving}>
            {saving ? 'Saving...' : 'Save Daily Check-In'}
          </button>
        </form>
      )}

      {message && <p role="status">{message}</p>}
    </main>
  )
}
