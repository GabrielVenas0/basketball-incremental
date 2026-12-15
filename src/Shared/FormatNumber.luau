--!strict
-- Abrevia números grandes: 1200 -> "1,2K", 3400000 -> "3,4M"
local SUFFIXES = { "K", "M", "B", "T", "Qa", "Qi" }

return function(value: number): string
  if value < 1000 then
    return tostring(math.floor(value))
  end

  local index = 0
  while value >= 1000 and index < #SUFFIXES do
    value /= 1000
    index += 1
  end

  -- Trunca para nunca mostrar mais do que o jogador tem
  local text = string.format("%.1f", math.floor(value * 10 + 1e-6) / 10)
  return (string.gsub(string.gsub(text, "%.0$", ""), "%.", ",")) .. SUFFIXES[index]
end
