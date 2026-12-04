export default function Placeholder({ title, owner }) {
  return (
    <section className="placeholder">
      <h1>{title}</h1>
      <p>This screen is coming from {owner}.</p>
      <p className="hint">Replace the entry in <code>src/features.jsx</code> with your real component.</p>
    </section>
  )
}
