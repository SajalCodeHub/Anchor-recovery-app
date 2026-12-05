// ONE PLACE TO PLUG IN YOUR SCREEN.
// Teammates: build your page component, import it here, and replace the
// Placeholder line for your feature. Your component receives { session }
// (session.user.id is the logged-in user). Do not edit Shell.jsx.
import Placeholder from './pages/Placeholder.jsx'
import PanicButton from './panic-button/PanicButton.tsx'
import { supabase } from './supabaseClient.js'

import DailyCheckInPage from './pages/DailyCheckInPage.jsx'
import StreakDashboardPage from './pages/StreakDashboardPage.jsx'

export const features = [
  { id: 'dashboard', label: 'Dashboard', // Role 2 (Sahar): streaks and daily check-ins
    component: () => (
      <div>
        <StreakDashboardPage />
        <DailyCheckInPage />
      </div>
    ) },

  { id: 'panic', label: 'Panic Button', // Role 4 (Assan)
    component: () => <PanicButton supabase={supabase} /> },
  { id: 'journal', label: 'Journal', // Role 5
    component: () => <Placeholder title="Journal" owner="Role 5" /> },
  { id: 'feed', label: 'Community', // Role 5: read handles from pseudonym_directory
    component: () => <Placeholder title="Community Feed" owner="Role 5" /> },
  { id: 'analytics', label: 'Trends', // Role 3 (Sajal)
    component: () => <Placeholder title="Trends" owner="Role 3 (Sajal)" /> },
]
