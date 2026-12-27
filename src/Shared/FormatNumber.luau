--!strict
-- Abrevia números grandes: 1200 -> "1.2K", 3400000 -> "3.4M". Depois do último sufixo: "1.2e66"
local SUFFIXES = {
  "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc",
  "UDc", "DDc", "TDc", "QaDc", "QiDc", "SxDc", "SpDc", "OcDc", "NoDc", "Vg",
}

-- Trunca para nunca mostrar mais do que o jogador tem
local function oneDecimal(value: number): string
  local text = string.format("%.1f", math.floor(value * 10 + 1e-6) / 10)
  return (string.gsub(text, "%.0$", ""))
end

return function(value: number): string
  if value < 1000 then
    return tostring(math.floor(value))
  end
  if value == math.huge then return "∞" end

  local short, index = value, 0
  while short >= 1000 and index < #SUFFIXES do
    short /= 1000
    index += 1
  end
  if short < 1000 then return oneDecimal(short) .. SUFFIXES[index] end

  local exponent = math.floor(math.log10(value))
  return oneDecimal(value / 10 ^ exponent) .. "e" .. exponent
end
