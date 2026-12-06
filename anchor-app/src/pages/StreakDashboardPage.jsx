
import { useEffect, useState } from 'react'
import { supabase } from '../supabaseClient'

export default function StreakDashboardPage() {
  const [streaks, setStreaks] = useState([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')

  useEffect(() => {
    let active = true

    async function loadStreaks() {
      try {
        const { data: authData, error: authError } =
          await supabase.auth.getUser()

        if (authError) throw authError
        if (!authData.user) {
          throw new Error('Please log in first.')
        }

        const { data, error: streakError } = await supabase
          .from('streak_stats')
          .select(
            'goal_id, goal_name, local_today, current_streak, longest_streak'
          )
          .order('goal_name')

        if (streakError) throw streakError

        if (active) setStreaks(data || [])
      } catch (err) {
        if (active) setError(err.message)
      } finally {
        if (active) setLoading(false)
      }
    }

    loadStreaks()

    window.addEventListener('role2:streaks-changed', loadStreaks)

    return () => {
      active = false
      window.removeEventListener('role2:streaks-changed', loadStreaks)
    }
  }, [])

  if (loading) return <p>Loading streak dashboard...</p>

  return (
    <main className="streak-dashboard">
      <h1>Streak Dashboard</h1>
      <p>View your progress for each recovery goal.</p>

      {error && <p role="alert">{error}</p>}

      {!error && streaks.length === 0 && (
        <p>No recovery goals found yet.</p>
      )}

      {streaks.map((streak) => (
        <section key={streak.goal_id} className="streak-card">
          <h2>{streak.goal_name}</h2>

          <p>
            <strong>Current Streak:</strong>{' '}
            {streak.current_streak} successful days
          </p>

          <p>
            <strong>Longest Streak:</strong>{' '}
            {streak.longest_streak} successful days
          </p>

          <p>
            <small>As of: {streak.local_today}</small>
          </p>
        </section>
      ))}
    </main>
  )
}
