-- Single-byte layout cells, translated to the existing plugin's Latin-1 texture slots.
local ids={
    ["А"]=128,
    ["Б"]=129,
    ["В"]=130,
    ["Г"]=131,
    ["Д"]=132,
    ["Е"]=133,
    ["Ж"]=134,
    ["З"]=135,
    ["И"]=136,
    ["Й"]=137,
    ["К"]=138,
    ["Л"]=139,
    ["М"]=140,
    ["Н"]=141,
    ["О"]=142,
    ["П"]=143,
    ["Р"]=144,
    ["С"]=145,
    ["Т"]=146,
    ["У"]=147,
    ["Ф"]=148,
    ["Х"]=149,
    ["Ц"]=150,
    ["Ч"]=151,
    ["Ш"]=152,
    ["Щ"]=153,
    ["Ъ"]=154,
    ["Ы"]=155,
    ["Ь"]=156,
    ["Э"]=157,
    ["Ю"]=158,
    ["Я"]=159,
    ["а"]=160,
    ["б"]=161,
    ["в"]=162,
    ["г"]=163,
    ["д"]=164,
    ["е"]=165,
    ["ж"]=166,
    ["з"]=167,
    ["и"]=168,
    ["й"]=169,
    ["к"]=170,
    ["л"]=171,
    ["м"]=172,
    ["н"]=173,
    ["о"]=174,
    ["п"]=175,
    ["р"]=176,
    ["с"]=177,
    ["т"]=178,
    ["у"]=179,
    ["ф"]=180,
    ["х"]=181,
    ["ц"]=182,
    ["ч"]=183,
    ["ш"]=184,
    ["щ"]=185,
    ["ъ"]=186,
    ["ы"]=187,
    ["ь"]=188,
    ["э"]=189,
    ["ю"]=190,
    ["я"]=191,
    ["Ё"]=192,
    ["ё"]=255,
    ["ą"]=194,
    ["ć"]=196,
    ["ę"]=197,
    ["ł"]=198,
    ["ń"]=200,
    ["ó"]=201,
    ["ś"]=202,
    ["ź"]=203,
    ["ż"]=204,
    ["Ą"]=205,
    ["Ć"]=206,
    ["Ę"]=207,
    ["Ł"]=208,
    ["Ń"]=209,
    ["Ó"]=210,
    ["Ś"]=211,
    ["Ź"]=212,
    ["Ż"]=213,
    ["ä"]=214,
    ["ö"]=215,
    ["ü"]=216,
    ["Ä"]=217,
    ["Ö"]=219,
    ["Ü"]=220,
    ["ß"]=221,
}
local reverse,transport={},{}
for ch,id in pairs(ids) do
    reverse[string.char(id)]=ch
    transport[string.char(id)]=string.char(192+math.floor(id/64),128+id%64)
end
local M={}
-- VISE may omit the standard UTF-8 library. Reject already packed font cells.
function M.valid(s)
    local i=s:find("[\128-\255]")
    if not i then return true end
    while i<=#s do
        local a,b=s:byte(i,i+1)
        if a<128 then i+=1
        else
            if a<194 or a>244 or not b then return false end
            if (a==224 and b<160) or (a==237 and b>=160) or (a==240 and b<144) or (a==244 and b>=144) then return false end
            local n=a<224 and 1 or a<240 and 2 or 3
            for j=i+1,i+n do
                local c=s:byte(j)
                if not c or c<128 or c>191 then return false end
            end
            i+=n+1
        end
    end
    return true
end
function M.encode(s)
    if not M.valid(s) then return s end
    return (s:gsub("[\0-\127\194-\244][\128-\191]*",function(c)
        if #c==1 then return c end
        if ids[c] then return string.char(ids[c]) end
        if c=="–" or c=="—" then return "-" end
        if c=="’" then return "'" end
        if c=="«" or c=="»" or c=="“" or c=="”" then return '"' end
        return " "
    end))
end
function M.decode(s) return (s:gsub("[\128-\255]",reverse)) end
function M.texture(s) return (s:gsub("[\128-\255]",transport)) end
M.extra="!:0A2I0K0Q2X1\\0!83@0H3P0S1X1[1`3!83@0C1H4P0T0X1[1`3!84@1H1P1X1`0!92A0C1I0K1Q0S1X1[1`4h0!84@1H4P0X1a3!80<0A2I2Q2X0Z0\\0!83C1J2T0X1[1a1!80<0@0C1H0J2P2T0X1\\0`0!2080<0@0C1H0J2P2T0X1\\0`0!80;1@0B1H2P3X0[1d0!:2A1D0I1L0Q1T0Y0\\0!81<0@1C1H4P0R0T0X0Z0\\0!80<0@0D0H4P0T0X0\\0!92@1D0H0L0P0T0X1[1b0!84@0D0H0L0P0T0X0\\0!83@1C1H1K1P3X0`0!93@1H0P1Y1\\0b1!84B0J0R0Z0!80<0A0C1I2R1Z0a0!:0@4H0J0L0P0R0T0Y2!90<0A2J0Q2X1[1!80;0@0C1H0K1P0S1X1[1`4l0!80<0@1D0H4R2\\0d0!80:0<0@0B0D0H0J0L0P0R0T0X0Z0\\0`4!80<0@0B0D0H0J0L0P0R0T0X0Z2`4!81A1I2Q1T0Y1\\0b1!80<0@0D0H2L0P0S1X0Z2`2!80@0H3P0S1X1[1`3!83C1I3T0X0[1a1!80:1@2D0H1L0P1T0X0Z2c0!93@1D0I3Q1T0Y0\\0d0!A2K1P4X1[1a1!92@3H1K1P0T0X1[1b0!@3H1K1P4X1[1a2!@4H1P1X1!A2I0K1Q0S1X1[1`4!A2H1K1P4X1b1!D0I2Q2X2\\0!A2K1R2[1a1!@0C1H1K1P2T0X1\\0!92@0C1H0K1P2T0X1\\0`0!@0C0H3P2X1[1d0!B2I1L0Q1T0Y0\\0!@1D0H1K1P4X0Z0\\0!@0D0H1L0P4X1\\0!A2H1K1P0T0X1[1b0!@4H1L0P1T0X1\\0!@3H1K1P1T0X1[1`3h0!A3H1P1X2\\0b2!@4J0R0Z0!@0D0H1K1Q2Z1b0i1!:0A3H0J0L0P0R0T0X4a2j0!A0D0I2R1Y0[1d0!@0C0H0K1P0S1X1[1a3!@0D0H1L0Q3\\0d0!@0D0H0J0L0P0R0T0X0Z0\\0a3!H0J0L0P0R0T0X4a3!@1I1Q3Y1\\0b1!@0D0H0L0P4X0Z2a1!@0H1P4X1[1a2!@3K1Q3X0[1a1!@0B1H2L0P1T0X4c0!A3H1L0Q3Y0\\0d0!103084@1H4P0X1`4!!A2K1P4X1[1a3k1!!;0A3H1P1X2\\0b2!A2H1K1P4X1b1k0!91A2I2Q1Y1b0!!:0@3H1L0P1T0X1\\0d0!:1A2H1K1P0T0X1[1b0!:1A2H1Q3[1a1!;0A3K1R0X2a3!:0A3K1R0Y1a3!:0B1I0K0Q2X1[1d0l0!3093@1H0P1Y1\\0b1!84@1H4P1X1a3k1!90A0I1P1Y1b2!2081<0@1D0H2L0P0R2X0[1d0!2092@1D0H0L0P0T0X1[1b0!2093@1H3S1X1[1a2!2084C1J1Q1X1`4!2084C1J1Q1X1`4!90;0A2K1P4X1[1a1!90;0A2H1K1P0T0X1[1b0!90;0@0D0H1L0P0T0X1[1a1!30:0A2I0K0Q2X1[1!!2092@1C1H0L0P0T0X1[1b0!103080<0@0D0H0L0P0T0X1[1b1!83@0C0H2P0S1X1[1b1!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!90;0A2H1K1P4X1b1!"
return M
