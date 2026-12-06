import { supabase } from './supabaseClient.js'
import DailyCheckInPage from './pages/DailyCheckInPage.jsx'
import StreakDashboardPage from './pages/StreakDashboardPage.jsx'
import PanicButton from './panic-button/PanicButton.tsx'
import JournalPage from './pages/JournalPage.jsx'
import FeedPage from './pages/FeedPage.jsx'
import AnalyticsPage from './pages/AnalyticsPage.jsx'

export const features = [
  {
    id: 'dashboard',
    label: 'Dashboard',
    component: () => (
      <div>
        <StreakDashboardPage />
        <DailyCheckInPage />
      </div>
    )
  },
  {
    id: 'panic',
    label: 'Panic Button',
    component: () => <PanicButton supabase={supabase} />
  },
  {
    id: 'journal',
    label: 'Journal',
    component: JournalPage
  },
  {
    id: 'feed',
    label: 'Community',
    component: FeedPage
  },
  {
    id: 'analytics',
    label: 'Trends',
    component: AnalyticsPage
  }
]
