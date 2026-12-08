// The chip row. Clicking a tag filters the grid.

function tagClass(tag, active, tagColors) {
  if (active) {
    if (tag === 'All') return 'border-raised bg-raised text-fg'
    return `border-transparent ${tagColors[tag]}`
  }
  return 'border-border bg-surface text-muted hover:border-dim hover:text-fg'
}

function TagFilter({ tags, activeTag, onSelect, tagColors }) {
  return (
    <div className="mt-4 flex flex-wrap gap-2">
      {tags.map((tag) => (
        <button
          key={tag}
          type="button"
          onClick={() => onSelect(tag)}
          className={`rounded-full border px-3 py-1 font-mono text-[11px] transition-colors ${tagClass(tag, tag === activeTag, tagColors)}`}
        >
          {tag}
        </button>
      ))}
    </div>
  )
}

export default TagFilter
