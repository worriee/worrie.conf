// Fullscreen detail view for one card, opened by clicking it.
import { useEffect } from 'react'
import { REPO_URL, BRANCH, cardLabels } from '../data.js'
import { DETAILS } from '../details.js'
import topRight from '../assets/top-right.png'

function CardModal({ card, onClose }) {
  const viewUrl = card.url || `${REPO_URL}/blob/${BRANCH}/conf/${encodeURI(card.path)}`

  useEffect(() => {
    function handleKeyDown(event) {
      if (event.key === 'Escape') onClose()
    }

    window.addEventListener('keydown', handleKeyDown)
    return () => window.removeEventListener('keydown', handleKeyDown)
  }, [onClose])

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-bg/85 p-4 backdrop-blur-sm"
      onClick={onClose}
    >
      <div
        role="dialog"
        aria-modal="true"
        aria-label={card.name}
        onClick={(event) => event.stopPropagation()}
        className="max-h-[90vh] w-full max-w-2xl overflow-y-auto rounded-xl border border-border bg-surface p-6 shadow-2xl"
      >
        <div className="flex items-start justify-between gap-4">
          <h2 className="font-mono text-lg text-fg">{card.name}</h2>
          <button
            type="button"
            onClick={onClose}
            aria-label="close"
            className="rounded border border-border px-2 py-0.5 font-mono text-xs text-muted transition-colors hover:text-fg"
          >
            esc
          </button>
        </div>

        <div className="mt-3 flex flex-wrap gap-1">
          {cardLabels(card).map((label) => (
            <span
              key={label}
              className="rounded bg-raised px-2 py-0.5 font-mono text-[10px] uppercase tracking-wider text-muted"
            >
              {label}
            </span>
          ))}
        </div>

        <ul className="mt-4 space-y-1">
          {card.bullets.map((bullet) => (
            <li key={bullet} className="flex gap-2 text-[13px] leading-snug text-muted">
              <span className="mt-[7px] h-1 w-1 shrink-0 rounded-full bg-dim" />
              <span>{bullet}</span>
            </li>
          ))}
        </ul>

        <p className="mt-4 text-sm leading-relaxed text-muted">
          {DETAILS[card.path] || 'No details yet.'}
        </p>

        <a
          href={viewUrl}
          target="_blank"
          rel="noreferrer"
          className="mt-5 inline-flex items-center gap-1 font-mono text-xs text-dim transition-colors hover:text-fg"
        >
          view on github
          <img src={topRight} alt="" aria-hidden="true" className="h-3 w-3 invert opacity-70" />
        </a>
      </div>
    </div>
  )
}

export default CardModal
