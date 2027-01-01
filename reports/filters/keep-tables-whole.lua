-- Hands LaTeX the piece that keeps a table on one page where it fits on one, and
-- marks the places between a table's groups of rows, or between the branches of
-- a table whose rows stand as a tree, where the piece may divide it. The page
-- breaks between the reports' sections become the piece's own, which leaves no
-- page almost empty; keep-tables-whole.tex, beside this file, says when.
if not FORMAT:match("latex") then
  return {}
end

--- Put the piece into the document's preamble. The metadata stays as it is.
function Meta()
  quarto.doc.include_file("in-header", "keep-tables-whole.tex")
end

-- What the piece looks for.
local MARK = "\\noalign{\\neoipcgroup}"

-- What the reports' `ia_hold_to_row_above()` puts behind the name of a row that
-- tells nothing without the one above it. The piece defines it as empty.
local WITH_ABOVE = "\\neoipcwithabove"

-- What the reports' `let_divide_above()` puts into a row that stands for itself,
-- in a table without groups. The piece defines it as empty.
local APART = "\\neoipcapart"

-- The rule above the heading of a group of rows, and the start of the heading,
-- a cell across all columns, as gt writes them.
local RULE = "(\\midrule\\addlinespace%[2%.5pt%])"
local HEADING = "(%s*\\multicolumn%{%d+%}%{>%{\\raggedright\\arraybackslash%}m%{)"

-- gt's indent of a row's label, and the points of it that make one level.
local INDENT = "\\hspace%*{([%d%.]+)pt}"
local POINTS_PER_LEVEL = 3.75

-- U+2002 EN SPACE, which the reports' `ia_indent_labels()` puts before a label
-- once for each level beyond the five that gt indents.
local ENSPACE = "\226\128\130"

--- How deep a row stands in the tree of its table: 0 for a label that nothing
--- indents.
--- @param row string a row's line of LaTeX
--- @return number
local function level_of(row)
  local label = row:match("^(.-)&") or row
  local _, beyond = label:gsub(ENSPACE, "")
  return (tonumber(label:match(INDENT)) or 0) / POINTS_PER_LEVEL + beyond
end

--- Mark the place above every row that stands less deep than the one before it:
--- a branch of the tree ends there, and no row stands apart from the first one
--- beneath it. A row that the reports hold to the one above it gets no mark, and
--- one that they say stands for itself gets it at any depth.
--- @param text string the LaTeX of a table, in which gt writes a row on a line
--- @return string
--- @return integer how many places it marks
local function mark_branches(text)
  local lines = {}
  local count = 0
  local in_body = false
  local above = nil
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    if line:find("\\endhead", 1, true) then
      in_body, above = true, nil
    elseif line:find("\\bottomrule", 1, true)
      or line:find("\\end{longtable", 1, true) then
      in_body = false
    elseif in_body and line:find("&", 1, true) and line:find("\\\\%s*$") then
      local level = level_of(line)
      if above and (level < above or line:find(APART, 1, true))
        and not line:find(WITH_ABOVE, 1, true) then
        line = MARK .. line
        count = count + 1
      end
      above = level
    end
    lines[#lines + 1] = line
  end
  return table.concat(lines, "\n"), count
end

-- The start of the group in which split-gt-footnote-block.lua sets a table's
-- notes, up to the settings by which it is told from any other.
local NOTES = "{\\setlength{\\parskip}{0pt}\\widowpenalty=10000 \\clubpenalty=10000 "

--- Set the notes of a table on a landscape page once more before themselves, for
--- the piece to measure. A page is landscape there where its text is wider than
--- high.
--- @param text string
--- @return string|nil the text with the notes twice, or nil where it holds none
local function measure_notes(text)
  local start = text:find(NOTES, 1, true)
  local notes = start and text:match("^%b{}", start)
  if not notes then
    return nil
  end
  return text:sub(1, start - 1)
    .. "\\ifdim\\textwidth>\\textheight\\neoipcmeasurenotes\n"
    .. notes .. "\n\\neoipcnotesmeasured\\fi\n" .. text:sub(start)
end

--- Mark the place above the heading of every group of rows but the first, whose
--- rule belongs to the table's head. It lies beneath the rule, which so closes
--- the part of a divided table on the one page, while the rule of the repeated
--- head opens the part on the next. It lies beneath the rule's space as well,
--- since booktabs would set more of it before anything else than that space. A
--- table without such headings has its marks between the branches of its rows.
--- A page break of Quarto's `pagebreak` shortcode becomes the piece's own, and
--- the notes of a table are measured before they are set.
---
--- @param el pandoc.RawBlock
--- @return pandoc.RawBlock|nil the rewritten block, or nil where nothing is
function RawBlock(el)
  if el.format ~= "latex" and el.format ~= "tex" then
    return nil
  end
  if el.text:match("^%s*\\newpage%s*{}%s*$") then
    return pandoc.RawBlock(el.format, "\\neoipcnewpage{}")
  end
  local text, count = el.text:gsub(RULE .. HEADING, function(rule, heading)
    return rule .. MARK .. heading
  end)
  if count == 0 then
    text, count = mark_branches(el.text)
  end
  local measured = measure_notes(text)
  if count == 0 and not measured then
    return nil
  end
  return pandoc.RawBlock(el.format, measured or text)
end
