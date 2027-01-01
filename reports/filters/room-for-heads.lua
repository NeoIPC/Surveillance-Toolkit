-- Hands LaTeX what it needs to give the head of every column the room for its
-- longest word. The reports set the widths of a table's columns in per cent, for
-- English heads, and a language with a longer word would break it. LaTeX can
-- measure the words, in the type and the script that it sets them in, so this
-- filter hands it the cells of the table before the table, and puts what each
-- column gains or gives into the widths; room-for-heads.tex, beside this file,
-- says how it shares the room. A table whose heads all fit stays as it is. A head
-- in a box of its own, as gt sets one over several columns, goes through a macro
-- of that piece, which keeps its words whole, and so does an interval that ends in
-- a word.
if not FORMAT:match("latex") then
  return {}
end

--- Put the piece into the document's preamble. The metadata stays as it is.
function Meta()
  quarto.doc.include_file("in-header", "room-for-heads.tex")
end

-- The width of a column, or of a cell across several, as gt writes a width in
-- per cent: the share of the line, and what gt takes off it.
local SHARE = "\\dimexpr ([%d%.]+)\\linewidth( %-2\\tabcolsep%-1%.5\\arrayrulewidth)"

-- What else stands in the columns of a table all of whose widths are such ones.
local OTHERS = {
  "@{\\extracolsep{\\fill}}",
  ">{\\raggedright\\arraybackslash}",
  ">{\\raggedleft\\arraybackslash}",
  ">{\\centering\\arraybackslash}",
}

--- The cells of a row: its parts between the `&` outside every group.
--- @param row string a row without the `\\` that ends it
--- @return string[]
local function cells_of(row)
  local cells = {}
  local depth, from, at = 0, 1, 1
  while at <= #row do
    local char = row:sub(at, at)
    if char == "\\" then
      at = at + 1
    elseif char == "{" then
      depth = depth + 1
    elseif char == "}" then
      depth = depth - 1
    elseif char == "&" and depth == 0 then
      cells[#cells + 1] = row:sub(from, at - 1)
      from = at + 1
    end
    at = at + 1
  end
  cells[#cells + 1] = row:sub(from)
  return cells
end

--- The rows on the lines of a piece of a table, in which gt writes a row on a
--- line, without the `\\` that ends each.
--- @param text string
--- @return string[]
local function rows_of(text)
  local rows = {}
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    local row = line:match("^(.*)\\\\%s*$")
    if row and row:find("&", 1, true) then
      rows[#rows + 1] = row
    end
  end
  return rows
end

--- Whether a cell prints anything.
--- @param cell string
--- @return boolean
local function has_text(cell)
  return cell:find("%S") ~= nil
end

--- How many columns a cell takes, and what stands in it.
--- @param cell string
--- @return number
--- @return string
local function span_of(cell)
  local count, content = cell:match("^%s*\\multicolumn{(%d+)}%b{}(%b{})%s*$")
  if not count then
    return 1, cell
  end
  content = content:sub(2, -2)
  -- The box as wide as the cell, in which gt sets a head over columns.
  return tonumber(count), content:match("^\\parbox{\\linewidth}(%b{})$") or content
end

--- The slashes of a head as places where LaTeX may divide it, should it have to.
--- @param cell string
--- @param column number the head's column
--- @return string
local function divide_at_slashes(cell, column)
  return (cell:gsub("([^%s\\])/([^%s\\])", "%1\\neoipcslash{" .. column .. "}%2"))
end

-- An interval without an upper limit up to its dash, and the word that it ends in.
local OPEN = "(%([^()&\\]-\u{2013})([^%d%s\\{}&()][^\\{}&()]*%))"

--- The open intervals of a table in parts: up to the dash, at which LaTeX may end a
--- line, from there on, and the mark behind, if there is one.
--- @param text string what follows the head of the table
--- @return string
local function divide_at_dashes(text)
  local rows, notes = text:match("^(.-)(\\end{longtable.*)$")
  if not rows then
    return text
  end
  rows = rows:gsub(OPEN .. "(\\textsuperscript%b{})", "\\neoipcopen{%1}{%2}{%3}")
  return rows:gsub(OPEN, "\\neoipcopen{%1}{%2}{}") .. notes
end

--- Hand LaTeX the cells of a table all of whose columns have a width in per
--- cent, and let each width take what LaTeX finds for the column.
--- @param el pandoc.RawBlock
--- @return pandoc.RawBlock|nil the rewritten block, or nil where nothing is
function RawBlock(el)
  if el.format ~= "latex" and el.format ~= "tex" then
    return nil
  end
  local start, stop, columns = el.text:find("\\begin{longtable%*?}(%b{})")
  if not start then
    return nil
  end
  local shares = {}
  local rest = columns:sub(2, -2):gsub("[pm]{" .. SHARE .. "}", function(share)
    shares[#shares + 1] = share
    return ""
  end)
  for _, other in ipairs(OTHERS) do
    rest = rest:gsub(other:gsub("%p", "%%%0"), "")
  end
  if #shares < 2 or rest:find("[^%s|]") then
    return nil
  end
  local opening, body = el.text:sub(stop + 1):match("^(.-\\endhead)(.*)$")
  if not opening or opening:find("\\endfirsthead", 1, true) then
    return nil
  end
  local caption, head = opening:match("^(.-)(\\toprule.*)$")
  if not caption then
    return nil
  end

  -- The heads of the columns stand in the last row. A head above them counts for
  -- its column where it stands over one alone.
  local measured = { "\\neoipcroombegin" }
  for _, share in ipairs(shares) do
    measured[#measured + 1] = "\\neoipcroomcolumn{" .. share .. "}"
  end
  local lines = {}
  for line in (head .. "\n"):gmatch("([^\n]*)\n") do
    local row, ending = line:match("^(.*)(\\\\%s*)$")
    if row and row:find("&", 1, true) then
      local cells = cells_of(row)
      local column = 1
      for i, cell in ipairs(cells) do
        local count, content = span_of(cell)
        if count == 1 and has_text(content) then
          cell = divide_at_slashes(cell, column)
          measured[#measured + 1] = "\\neoipcroomhead{" .. column .. "}{"
            .. divide_at_slashes(content, column) .. "}"
        end
        cell = cell:gsub("(\\parbox{\\linewidth})(%b{})", "%1{\\neoipcheadover%2}", 1)
        cells[i] = cell:gsub(SHARE, "\\dimexpr %1\\linewidth+\\neoipcroomof{"
          .. column .. "}{" .. (column + count - 1) .. "}%2", 1)
        column = column + count
      end
      line = table.concat(cells, "&") .. ending
    end
    lines[#lines + 1] = line
  end
  head = table.concat(lines, "\n"):gsub("\n$", "")

  body = divide_at_dashes(body)

  -- What the columns print beneath their heads says how much room each can give. A
  -- cell over several columns has the room of them all and says nothing of one.
  measured[#measured + 1] = "\\neoipcroomcells{%"
  for _, row in ipairs(rows_of(body)) do
    local column = 1
    for _, cell in ipairs(cells_of(row)) do
      local count, content = span_of(cell)
      if count == 1 and column <= #shares and has_text(content) then
        measured[#measured + 1] = "\\neoipcroomcell{" .. column .. "}{" .. content .. "}"
      end
      column = column + count
    end
  end
  measured[#measured + 1] = "}\\neoipcroomend"

  local column = 0
  local widths = columns:gsub("([pm]{)" .. SHARE, function(kind, share, less)
    column = column + 1
    return kind .. "\\dimexpr " .. share .. "\\linewidth+\\neoipcroomof{" .. column
      .. "}{" .. column .. "}" .. less
  end)
  return pandoc.RawBlock(el.format, el.text:sub(1, start - 1)
    .. table.concat(measured, "%\n") .. "%\n"
    .. el.text:sub(start, stop - #columns) .. widths .. caption .. head .. body)
end
