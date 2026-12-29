-- gt sets the heading of a row group in one cell across all columns, a
-- paragraph as wide as the table: `m{1\linewidth}` in a table of the full text
-- width.  LaTeX adds `\tabcolsep` on both sides of a `\multicolumn` cell, so
-- the cell and every rule of the table end two `\tabcolsep`, 12 pt, beyond the
-- text's right margin.  The paragraph takes those two off its width; the box
-- that gt puts into it follows, since `\linewidth` is the paragraph's own width
-- there.
if not FORMAT:match("latex") then
  return {}
end

-- The start of a cell across several columns, up to the width of its
-- paragraph, and what follows the width.
local CELL = "(\\multicolumn%{%d+%}%{>%{\\raggedright\\arraybackslash%}m%{)([^{}]+)(%}%}%{)"

--- Take the cell's own `\tabcolsep` off the width of a group's heading.
---
--- gt writes a second cell of this shape, over the columns of a stub in several
--- columns, and has taken `\tabcolsep` off its width already: a width that
--- names it stays as it is.
---
--- @param el pandoc.RawBlock
--- @return pandoc.RawBlock|nil the rewritten block, or nil where nothing is
function RawBlock(el)
  if el.format ~= "latex" and el.format ~= "tex" then
    return nil
  end
  local text = el.text:gsub(CELL, function(open, width, close)
    if width:find("\\tabcolsep", 1, true) then
      return nil
    end
    return open .. "\\dimexpr " .. width .. "-2\\tabcolsep\\relax" .. close
  end)
  if text == el.text then
    return nil
  end
  return pandoc.RawBlock(el.format, text)
end
