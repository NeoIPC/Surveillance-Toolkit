-- Hands LaTeX the piece that keeps a table on one page where it fits on one, and
-- marks the places between a table's groups of rows, where the piece may divide
-- it; keep-tables-whole.tex, beside this file, says when.
if not FORMAT:match("latex") then
  return {}
end

--- Put the piece into the document's preamble. The metadata stays as it is.
function Meta()
  quarto.doc.include_file("in-header", "keep-tables-whole.tex")
end

-- The rule above the heading of a group of rows, and the start of the heading,
-- a cell across all columns, as gt writes them.
local RULE = "(\\midrule\\addlinespace%[2%.5pt%])"
local HEADING = "(%s*\\multicolumn%{%d+%}%{>%{\\raggedright\\arraybackslash%}m%{)"

--- Mark the place above the heading of every group of rows but the first, whose
--- rule belongs to the table's head. It lies beneath the rule, which so closes
--- the part of a divided table on the one page, while the rule of the repeated
--- head opens the part on the next. It lies beneath the rule's space as well,
--- since booktabs would set more of it before anything else than that space.
---
--- @param el pandoc.RawBlock
--- @return pandoc.RawBlock|nil the rewritten block, or nil where nothing is
function RawBlock(el)
  if el.format ~= "latex" and el.format ~= "tex" then
    return nil
  end
  local text, count = el.text:gsub(RULE .. HEADING, "%1\\noalign{\\neoipcgroup}%2")
  if count == 0 then
    return nil
  end
  return pandoc.RawBlock(el.format, text)
end
