// Page layout: header, search, tags, grid, count, modal and footer.
import { useState } from 'react'
import { CARDS, TAGS, cardLabels } from './data.js'
import SearchBar from './components/SearchBar.jsx'
import TagFilter from './components/TagFilter.jsx'
import Card from './components/Card.jsx'
import CardModal from './components/CardModal.jsx'
import Footer from './components/Footer.jsx'

// True when a card fits the current search text and active tag.
function matches(card, query, activeTag) {
  if (activeTag === 'Scripts') {
    if (!card.path.endsWith('.sh')) {
      return false
    }
  } else if (activeTag !== 'All' && !cardLabels(card).includes(activeTag)) {
    return false
  }

  const text = query.trim().toLowerCase()
  if (!text) {
    return true
  }

  const haystack = [card.name, card.path, ...cardLabels(card), ...card.bullets].join(' ').toLowerCase()
  return haystack.includes(text)
}

function App() {
  const [query, setQuery] = useState('')
  const [activeTag, setActiveTag] = useState('All')
  const [selected, setSelected] = useState(null)

  const visible = CARDS.filter((card) => matches(card, query, activeTag))

  return (
    <div className="flex min-h-screen flex-col bg-bg text-fg">
      <header className="mx-auto w-full max-w-6xl px-4 pt-8 sm:px-6">
        <span className="font-mono text-xl font-bold tracking-tight text-fg">
          worrie<span className="text-orange">.conf</span>
        </span>

        <SearchBar value={query} onChange={setQuery} />
        <TagFilter tags={TAGS} activeTag={activeTag} onSelect={setActiveTag} />
      </header>

      <main className="mx-auto w-full max-w-6xl flex-1 px-4 py-5 sm:px-6">
        {visible.length === 0 ? (
          <p className="py-16 text-center font-mono text-sm text-muted">
            no matches for &quot;{query || activeTag}&quot;
          </p>
        ) : (
          <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-3">
            {visible.map((card) => (
              <Card key={card.path} card={card} onOpen={setSelected} />
            ))}
          </div>
        )}
      </main>

      <p className="mx-auto w-full max-w-6xl px-4 pb-4 text-center font-mono text-xs text-dim sm:px-6">
        {visible.length} of {CARDS.length}
      </p>

      <Footer />

      {selected && <CardModal card={selected} onClose={() => setSelected(null)} />}
    </div>
  )
}

export default App
