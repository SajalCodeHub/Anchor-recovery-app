import { useEffect, useState } from "react";
import { supabase } from "../supabaseClient";
import Dashboard from "../analytics/Dashboard.jsx";

function validTimezone(value) {
  try {
    new Intl.DateTimeFormat("en-US", {
      timeZone: value
    }).format(new Date());

    return true;
  } catch {
    return false;
  }
}

export default function AnalyticsPage({ session }) {
  const userId = session?.user?.id;

  if (!userId) {
    return <p>Sign in to view your recovery trends.</p>;
  }

  return (
    <AuthenticatedAnalytics
      key={userId}
      userId={userId}
    />
  );
}

function AuthenticatedAnalytics({ userId }) {
  const [goals, setGoals] = useState([]);
  const [timezone, setTimezone] = useState("UTC");
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [attempt, setAttempt] = useState(0);

  useEffect(() => {
    let cancelled = false;

    async function loadContext() {
      setLoading(true);
      setError("");

      try {
        const [goalResult, profileResult] =
          await Promise.all([
            supabase
              .from("recovery_goals")
              .select(
                "goal_id,goal_name,start_date,is_active"
              )
              .eq("user_id", userId)
              .order("is_active", {
                ascending: false
              })
              .order("created_at", {
                ascending: false
              }),

            supabase
              .from("profiles")
              .select("timezone")
              .eq("id", userId)
              .single()
          ]);

        if (goalResult.error) {
          throw goalResult.error;
        }

        if (profileResult.error) {
          throw profileResult.error;
        }

        const profileTimezone =
          profileResult.data?.timezone;

        if (!profileTimezone ||
            !validTimezone(profileTimezone)) {
          throw new Error(
            "Your profile time zone is invalid. Update your profile before viewing trends."
          );
        }

        if (!cancelled) {
          setGoals(goalResult.data ?? []);
          setTimezone(profileTimezone);
        }

      } catch (err) {
        if (!cancelled) {
          setError(
            err.message ||
            "Unable to load recovery goals."
          );
        }
      } finally {
        if (!cancelled) {
          setLoading(false);
        }
      }
    }

    loadContext();

    return () => {
      cancelled = true;
    };
  }, [userId, attempt]);

  if (loading) {
    return (
      <p role="status">
        Loading your recovery goals...
      </p>
    );
  }

  if (error) {
    return (
      <section>
        <h1>Recovery trends</h1>
        <p role="alert">{error}</p>
        <button
          onClick={() =>
            setAttempt(previous => previous + 1)
          }
        >
          Try again
        </button>
      </section>
    );
  }

  if (!goals.length) {
    return (
      <section>
        <h1>Recovery trends</h1>
        <p>
          No recovery goals are available yet.
          Create a recovery goal to begin tracking
          your progress.
        </p>
        <a href="#/dashboard">
          Go to dashboard
        </a>
      </section>
    );
  }

  return (
    <Dashboard
      client={supabase}
      userId={userId}
      goals={goals}
      initialGoal={goals[0].goal_id}
      timezone={timezone}
    />
  );
}