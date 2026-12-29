-- gt writes a footnoted longtable's source note as a minipage of the full text
-- width.  A minipage is a box: it cannot divide across pages, so where the
-- table ends near a page foot the whole note block jumps to the next page and
-- leaves the space under the table empty.  This filter takes the box apart:
-- the note's paragraphs stand in a group of braces instead, ordinary vertical
-- material LaTeX can break between pages where a full-width box never could.
-- gt keeps the notes of a block in one paragraph, divided by forced line
-- breaks.  A page may break a paragraph at any of its lines; the widow and
-- club penalties guard only the lines next to a paragraph's start and end,
-- so a page could tear a line out of the middle of a two-line note.  The
-- group therefore ends every note line gt divides with a forced break as a
-- paragraph of its own, holds `\parskip`
-- at zero so the notes keep their one-line spacing without the box, and
-- carries the widow and club penalties at ten thousand; the two penalties
-- hold a note's first and last line to its body, so a note of up to three
-- lines keeps together.  A note of four or more lines can still divide in its
-- middle, with two lines at least on each side.  A note of a single line can
-- still fall alone to a page's head or foot along with its paragraph — that
-- is inherent to letting the block divide, which is what the box never let
-- TeX do.  A closing brace does not end an open paragraph, so the group still
-- ends with an explicit `\par` before it; the last note's own `\par` stands
-- beside it.
--
-- Zeroing `\parfillskip` needs no separate repair here: the empty overfull
-- box of one em that KOMA-Script's `parskip=half` gave the boxed note came
-- from the box filling the line with the last one; a paragraph of ordinary
-- text never fills its last line that way.  The zeroed `\parskip` acts where
-- a `\par` runs with it in effect: the glue between the notes comes out zero,
-- and the explicit `\par` inside the group zeroes what would stand below the
-- block.  A prose paragraph written directly before the block keeps the
-- document's space above it — its `\par` runs before the group's
-- `\setlength` reaches it; no source file of the reports holds a note block
-- written by hand, so no printed report has that shape — gt always closes
-- the longtable above its note, which stands in vertical space instead.
--
-- gt's footnoted table without the longtable stands under `\centering` inside
-- a float, where the note cannot reach a page's foot on its own; the longtable
-- check keeps this filter off that form.
if not FORMAT:match("latex") then
  return {}
end

--- Whether a raw LaTeX block is LaTeX for which a longtable ends here.
--- @param el pandoc.RawBlock
--- @param needle string plain substring
--- @return boolean
local function block_holds(el, needle)
  return el.t == "RawBlock"
    and (el.format == "latex" or el.format == "tex")
    and el.text:find(needle, 1, true) ~= nil
end

--- How often a plain substring occurs in a string.
--- @param text string
--- @param needle string plain substring
--- @return number
local function count_of(text, needle)
  local count = 0
  local from = 1
  while true do
    local found = text:find(needle, from, true)
    if not found then
      return count
    end
    count = count + 1
    from = found + #needle
  end
end

--- Stand gt's source note outside its unbreakable box.
---
--- gt's chunk output reaches pandoc's reader as LaTeX verbatim, and the reader
--- hands on every LaTeX environment as a raw block of its own: the longtable
--- and the note minipage are separate blocks, the note block coming directly
--- after the one that ends the longtable.  Where one block holds the whole
--- table (a fenced chunk, an author's raw block), the closed longtable stands
--- in the same block before the note.  Shapes beyond gt's stay untouched
--- where a guard recognises them: a note whose minipage is not of the full
--- text width, a block holding more than one note block or a minipage within
--- the note (which an unwrapping of the first close would tear apart), and a
--- note that opens before the longtable closes, which is not the source note
--- gt puts under its table.  A hand-written block no guard catches is
--- rewritten like gt's, and the rewrite turns every forced break in the note
--- body into `\par` — the row ends of an inner tabular included.
---
--- @param blocks pandoc.Blocks
--- @return pandoc.Blocks|nil the rewritten blocks, or nil where none are
function Blocks(blocks)
  local changed = false
  local rewritten = {}
  for i = 1, #blocks do
    local block = blocks[i]
    local note_open = "\\begin{minipage}{\\linewidth}"
    if block_holds(block, note_open)
      and count_of(block.text, note_open) == 1
      and count_of(block.text, "\\end{minipage}") == 1 then
      local note_start = block.text:find(note_open, 1, true)
      local longtable_end = block.text:find("\\end{longtable", 1, true)
      local triggers = false
      if longtable_end and note_start > longtable_end then
        triggers = true
      elseif block.text:find("\\begin{longtable", 1, true) == nil
        and i > 1 and block_holds(blocks[i - 1], "\\end{longtable") then
        triggers = true
      end
      local text
      if triggers then
        local close = "\\end{minipage}"
        local note_end = block.text:find(close, 1, true)
        if note_end > note_start then
          local note_body = block.text
            :sub(note_start + #note_open, note_end - 1)
            :gsub("\\\\\r?\n", "\\par\n")
          text = block.text:sub(1, note_start - 1)
            .. "{\\setlength{\\parskip}{0pt}\\widowpenalty=10000 \\clubpenalty=10000 "
            .. note_body
            .. "\\par}"
            .. block.text:sub(note_end + #close)
        end
      end
      if text then
        block = pandoc.RawBlock(block.format, text)
        changed = true
      end
    end
    rewritten[i] = block
  end
  if not changed then
    return nil
  end
  return pandoc.Blocks(rewritten)
end
