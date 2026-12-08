// One config card: name, bullets, labels and a View link to GitHub.
import { REPO_URL, BRANCH, cardLabels } from '../data.js'
import topRight from '../assets/top-right.png'

function Card({ card, onOpen }) {
  const viewUrl = `${REPO_URL}/blob/${BRANCH}/conf/${encodeURI(card.path)}`

  function handleKeyDown(event) {
    if (event.key === 'Enter' || event.key === ' ') {
      event.preventDefault()
      onOpen(card)
    }
  }

  return (
    <article
      role="button"
      tabIndex={0}
      onClick={() => onOpen(card)}
      onKeyDown={handleKeyDown}
      className="group flex min-h-[184px] cursor-pointer flex-col gap-2 rounded-lg border border-border bg-surface p-4 text-left transition-colors hover:border-dim focus:outline-none focus-visible:border-muted"
    >
      <h2 className="truncate font-mono text-sm text-fg" title={card.name}>
        {card.name}
      </h2>
      <ul className="flex-1 space-y-1 py-1">
        {card.bullets.map((bullet) => (
          <li key={bullet} className="flex gap-2 text-[13px] leading-snug text-muted">
            <span className="mt-[7px] h-1 w-1 shrink-0 rounded-full bg-dim" />
            <span>{bullet}</span>
          </li>
        ))}
      </ul>
      <div className="mt-auto flex items-center justify-between gap-2">
        <div className="flex flex-wrap gap-1">
          {cardLabels(card).map((label) => (
            <span
              key={label}
              className="rounded bg-raised px-2 py-0.5 font-mono text-[10px] uppercase tracking-wider text-muted"
            >
              {label}
            </span>
          ))}
        </div>
        <a
          href={viewUrl}
          target="_blank"
          rel="noreferrer"
          onClick={(event) => event.stopPropagation()}
          onKeyDown={(event) => event.stopPropagation()}
          className="flex items-center gap-1 font-mono text-xs text-dim transition-colors hover:text-fg"
          title={`view ${card.path} on github`}
        >
          <img
            src={topRight}
            alt=""
            aria-hidden="true"
            className="h-3 w-3 invert opacity-70 transition-opacity group-hover:opacity-100"
          />
          View
        </a>
      </div>
    </article>
  )
}

export default Card
