// Search input. The "/" chip sits on the right and pressing "/" focuses the input.
import { useEffect, useRef, useState } from 'react'

function SearchBar({ value, onChange }) {
  const inputRef = useRef(null)
  const [focused, setFocused] = useState(false)

  useEffect(() => {
    function handleKeyDown(event) {
      const tag = document.activeElement?.tagName
      const typing = tag === 'INPUT' || tag === 'TEXTAREA'
      if (event.key === '/' && !typing) {
        event.preventDefault()
        inputRef.current?.focus()
      }
    }

    window.addEventListener('keydown', handleKeyDown)
    return () => window.removeEventListener('keydown', handleKeyDown)
  }, [])

  return (
    <div className="relative mt-6">
      <input
        ref={inputRef}
        type="search"
        value={value}
        onChange={(event) => onChange(event.target.value)}
        onFocus={() => setFocused(true)}
        onBlur={() => setFocused(false)}
        placeholder="Search configs, scripts, dotfiles..."
        aria-label="Search configs, scripts, dotfiles..."
        className="w-full rounded-md border border-border bg-surface py-2.5 pl-4 pr-10 font-mono text-sm text-fg placeholder:text-dim focus:border-muted focus:outline-none"
      />
      {!value && !focused && (
        <button
          type="button"
          onClick={() => inputRef.current?.focus()}
          aria-label="focus search"
          className="absolute right-2 top-1/2 -translate-y-1/2 rounded border border-border bg-raised px-1.5 py-0.5 font-mono text-[10px] text-muted transition-colors hover:text-fg"
        >
          /
        </button>
      )}
    </div>
  )
}

export default SearchBar
