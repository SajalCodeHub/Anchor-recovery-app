# ANCHOR Recovery Analytics

The analytics dashboard displays recovery history, check-in success rates,
relapse counts, urge measurements and panic-event outcomes.

## Development

Run the following commands from this directory:

    npm ci
    npm run dev

## Testing

    npm test
    npm run build

## Data

The standalone application uses synthetic data exported from the local
PostgreSQL integration database. Daily, weekly and monthly views are
available through the time interval selector.

## Application integration

The Dashboard component accepts an authenticated Supabase client,
the current user identifier, available recovery goals and an initial
goal identifier.

    <Dashboard
      key={session.user.id}
      client={supabase}
      userId={session.user.id}
      goals={userGoals}
      initialGoal={selectedGoalId}
    />

The component calls public.role3_recovery_trends using the existing
authenticated session. Database authorization is enforced independently.

Date ranges use an inclusive starting date and exclusive ending date.
Unrecorded days are not treated as relapses. Missing urge measurements
are not treated as zero.

The standalone entry point uses demonstration data rather than
connecting to a live Supabase project.

Integration with the application authentication and navigation
components requires verification against the team's frontend.
