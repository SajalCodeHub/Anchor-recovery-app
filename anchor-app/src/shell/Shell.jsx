import { useEffect, useState } from 'react'
import { supabase } from '../supabaseClient'
import { AnchorMark } from '../pages/AuthPage.jsx'
import ProfilePage from '../pages/ProfilePage.jsx'
import { features } from '../features.jsx'
import './shell.css'

const readHash = () => window.location.hash.replace(/^#\/?/, '')

export default function Shell({ session }) {
  const [route, setRoute] = useState(readHash() || features[0].id)

  useEffect(() => {
    const onHash = () => setRoute(readHash() || features[0].id)
    window.addEventListener('hashchange', onHash)
    return () => window.removeEventListener('hashchange', onHash)
  }, [])

  const active = features.find((f) => f.id === route)
  const Page = active ? active.component : null

  return (
    <div className="shell">
      <header className="topbar">
        <a className="brand" href={`#/${features[0].id}`}><AnchorMark /> <span>Anchor</span></a>
        <nav aria-label="Main">
          {features.map((f) => (
            <a key={f.id} href={`#/${f.id}`} aria-current={route === f.id ? 'page' : undefined}>{f.label}</a>
          ))}
        </nav>
        <div className="account">
          <a href="#/profile" aria-current={route === 'profile' ? 'page' : undefined}>Profile</a>
          <button className="link" onClick={() => supabase.auth.signOut()}>Log out</button>
        </div>
      </header>
      <main className="content">
        {route === 'profile' ? <ProfilePage session={session} />
          : Page ? <Page session={session} />
          : <p>Page not found. <a href={`#/${features[0].id}`}>Go to the dashboard</a>.</p>}
      </main>
    </div>
  )
}
