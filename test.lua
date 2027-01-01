-- Offline fixtures. No network needed: lua5.4 test.lua
local now = 1798800600000 -- 01.01.2027 10:50 UTC
local routes, calls, logs, store = {}, {}, {}, {}
local settings = {}
local function norm(s)
  local out = {}
  for _, code in utf8.codes(s) do
    if code >= 0x410 and code <= 0x42f then code = code + 32 end
    if code == 0x401 or code == 0x451 then code = 0x435 end
    local c = utf8.char(code)
    out[#out + 1] = (c:match("^%w$") or code >= 0x430 and code <= 0x44f) and c:lower() or " "
  end
  return (table.concat(out):gsub("%s+", " "):gsub("^%s*(.-)%s*$", "%1"))
end
jarvis = {
  settings = settings, now = function() return now end, norm = norm, status = function() end,
  log = function(m) logs[#logs + 1] = m end,
  store = {get = function(k) return store[k] end, set = function(k, v) store[k] = v end},
  urlencode = function(s) return (s:gsub("[^%w%-_%.~]", function(c) return string.format("%%%02X", c:byte()) end)) end,
  json = {decode = function(s) return assert(load("return " .. s))() end},
  fetch = function(url, opts)
    assert(url:match("^https://") and opts.timeout_ms >= 1000 and opts.timeout_ms <= 3500)
    calls[#calls + 1] = url
    for _, r in ipairs(routes) do
      if url:find(r[1], 1, true) then
        now = now + (r.ms or 300)
        if r.error then error(r.error) end
        return {ok = (r.status or 200) == 200, status = r.status or 200, body = r[2]}
      end
    end
    now = now + opts.timeout_ms
    error("timeout")
  end,
}
local function load_plugin(over, list)
  for k in pairs(settings) do settings[k] = nil end
  for k, v in pairs(over or {}) do settings[k] = v end
  routes, calls, logs, store = list, {}, {}, {}
  now = now + 3600000
  return dofile("main.lua").tools[1].handler
end
local function has(text, part) assert(text:find(part, 1, true), "нет «" .. part .. "» в:\n" .. text) end
local function none(text, part) assert(not text:find(part, 1, true), "лишнее «" .. part .. "» в:\n" .. text) end
local function asked(part) for _, u in ipairs(calls) do if u:find(part, 1, true) then return true end end return false end

local function result(title, url, text)
  return '<h2><a rel="nofollow" class="result__a" href="//duckduckgo.com/l/?uddg=' .. jarvis.urlencode(url) .. '&amp;rut=1">' .. title
    .. '</a></h2><a class="result__url" href="x"> ' .. url .. ' </a><a class="result__snippet" href="x">' .. text .. "</a>"
end
local function item(title, site, date)
  return "<item><title>" .. title .. " - " .. site .. "</title><pubDate>" .. date .. ' GMT</pubDate><source url="https://x.ru">' .. site .. "</source></item>"
end

-- 1. Plain news open the top feed instead of asking for a topic.
local feed = "<rss>" .. item("В Москве открыли станцию метро", "URA.RU", "Fri, 01 Jan 2027 03:02:00")
  .. item("Станцию метро открыли в Москве", "РБК", "Fri, 01 Jan 2027 04:00:00")
  .. item("В Дудинке прошёл снегопад", "DW", "Fri, 01 Jan 2027 02:04:00")
  .. item("Овечкин забил гол", "Спорт", "Thu, 31 Dec 2026 22:18:00")
  .. item("Старая история", "Архив", "Tue, 01 Dec 2026 10:00:00") .. "</rss>"
local ask = load_plugin({}, {{"news.google.com/rss?", feed}})
local out = ask({query = "главные новости", kind = "news", period = "day", subject = "", alternate = ""})
has(out, "В Москве открыли станцию метро (URA.RU, 01.01.2027)") has(out, "Дудинке") has(out, "Овечкин")
none(out, "Станцию метро открыли") none(out, "Старая история")
assert(#calls == 1)
ask({query = "Главные новости!", kind = "news", period = "day"})
assert(#calls == 1, "the second call is cached")

-- 2. Sections: in 1.0.0 every headline was rejected for these requests.
for query, section in pairs({["Россия свежие новости сегодня"] = "NATION", ["технологии свежие новости"] = "TECHNOLOGY",
  ["свежие новости технологий"] = "TECHNOLOGY", ["новости спорта"] = "SPORTS", ["новости в мире"] = "WORLD"}) do
  ask = load_plugin({}, {{"/topic/" .. section .. "?", feed}})
  has(ask({query = query, kind = "news", period = "day"}), "Овечкин забил гол")
end

-- 3. Topic news: headlines naming the topic go first; a month is tried when a week is empty.
ask = load_plugin({}, {{"when:7d", "<rss></rss>"}, {"when:30d", "<rss>" .. item("Погода в области", "А", "Thu, 31 Dec 2026 10:00:00")
  .. item("В Казани открыли каток", "Б", "Wed, 30 Dec 2026 10:00:00") .. "</rss>"}})
out = ask({query = "новости Казань"})
has(out, "1. В Казани открыли каток") has(out, "2. Погода в области")
-- No news at all: ordinary search.
ask = load_plugin({}, {{"news.google.com", "<rss></rss>"}, {"duckduckgo", result("Клин", "https://a.ru/1", "Новости Клин тут")}})
has(ask({query = "новости Клин", kind = "news"}), "Новости Клин тут")

-- A silent feed is not asked twice.
ask = load_plugin({}, {{"duckduckgo", result("Клин", "https://a.ru/1", "Новости Клин тут")}})
has(ask({query = "новости Клин", kind = "news"}), "Новости Клин тут")
assert(not asked("when:30d"))

-- 4. Ordinary question: DuckDuckGo first, no page read when the excerpt has the answer, no ads.
local ddg = '<a class="result__a" href="https://duckduckgo.com/y.js?ad=1">Билеты со скидкой</a><a class="result__snippet">Реклама билета 1 ₽</a>'
  .. result("Тверь — Клин, цена билетов", "https://www.rasp.ru/a?from=1&to=2", "Цена <b>билета</b> на электричку Клин Тверь по полному тарифу — от 295 ₽.")
  .. result("Электрички Клин", "https://b.ru/2", "Расписание электричек Клин на завтра.")
  .. result("Рецепт борща", "https://c.ru/3", "Свёкла и капуста.")
  .. result("Тверь", "https://d.ru/4", "Станция Тверь, электрички.")
ask = load_plugin({}, {{"duckduckgo", ddg}})
out = ask({query = "Клин Тверь стоимость билета электричка", kind = "web", period = "week"})
has(out, "1. Тверь — Клин, цена билетов (rasp.ru)") has(out, "от 295 ₽") none(out, "Реклама") none(out, "борща")
has(out, "Сегодня 01.01.2027")
assert(#calls == 1 and not asked("freeserp"))
-- Engines are silent: use news headlines and skip FreeSerp for two minutes.
ask = load_plugin({ddg = false}, {{"news.google.com/rss/search", "<rss>" .. item("Финляндия выиграла чемпионат мира по хоккею 2026", "Лента", "Mon, 01 Jun 2026 08:00:00") .. "</rss>"}})
out = ask({query = "кто выиграл чемпионат мира по хоккею 2026"})
has(out, "Финляндия выиграла чемпионат мира по хоккею 2026 (Лента, 01.06.2026)")
calls = {}
ask({query = "чемпионат мира по хоккею счёт"})
assert(not asked("freeserp") and asked("news.google.com"))

-- 5. No answer in the excerpt: open the best page with its full address and take the matching lines.
local page = [[<html><head><title>Каток</title><script>var каток = "мусор";</script></head><body><nav>Каток меню</nav>
<h1>Каток в парке</h1><p>Добро пожаловать.</p><h2>Режим работы катка</h2><p>Каток открыт каждый день с 10:00 до 22:00, вход свободный.</p>
<table><tr><td>Прокат коньков</td><td>300 рублей</td></tr></table></body></html>]]
ask = load_plugin({}, {{"duckduckgo", result("Каток в парке", "https://park.ru/k?id=7", "Каток приглашает гостей.")
  .. result("Каток 2", "https://x.ru/", "Режим катка уточняйте.") .. result("Каток 3", "https://y.ru/", "Каток закрыт летом.")}, {"park.ru/k?id=7", page}})
out = ask({query = "каток в парке режим работы"})
has(out, "Со страницы:") has(out, "с 10:00 до 22:00") none(out, "мусор") none(out, "меню")
-- A huge page is cut without breaking a letter.
for shift = 0, 3 do
  local huge = "<p>" .. ("x"):rep(shift) .. "Каток в парке, режим работы: с 9:00</p>" .. ("<p>Посторонняя строка про погоду</p>"):rep(6000)
  ask = load_plugin({}, {{"duckduckgo", result("Каток", "https://park.ru/h", "Каток в парке.")}, {"park.ru/h", huge}})
  has(ask({query = "каток в парке режим работы"}), "с 9:00")
end
-- Fast mode reads no pages.
ask = load_plugin({mode = "Быстрый"}, {{"duckduckgo", ddg}})
ask({query = "электрички Клин"})
assert(#calls == 1)

-- A number next to a word is not a date yet: go on to the next page.
local two = {{"duckduckgo", result("Премьера фильма Ёлки", "https://one.ru/", "Премьера скоро.") .. result("Ёлки, премьера", "https://two.ru/", "Премьера фильма.")
  .. result("Ёлки", "https://three.ru/", "Премьера фильма.")}, {"one.ru", "<p>Премьера фильма Ёлки: 16 серий смеха.</p>"}, {"two.ru", "<p>Премьера фильма Ёлки назначена на 24 декабря.</p>"}}
has(load_plugin({}, two)({query = "когда премьера фильма Ёлки"}), "на 24 декабря")

-- 6. DuckDuckGo asks to wait: the next source at once, the pause survives a restart, unrelated pages are dropped.
local spare = [[{results={{title="Телепрограмма",url="https://tv.ru/",snippet="Расписание передач"},
  {title="Викторина",url="https://ntv.ru/m",snippet="Время показа Викторины — 14:00"}}}]]
local list = {{"duckduckgo", "anomaly-modal", status = 202}, {"freeserp", spare}}
ask = load_plugin({}, list)
out = ask({query = "Викторина время показа"})
has(out, "14:00") none(out, "Телепрограмма")
assert(store.ddg_pause.level == 1)
calls = {}
ask({query = "Викторина ведущий время"})
assert(not asked("duckduckgo") and asked("freeserp"))
calls = {}
dofile("main.lua").tools[1].handler({query = "Викторина призы время"})
assert(not asked("duckduckgo"), "the pause is stored")

-- 7. Everything is silent: an honest reply within the budget.
ask = load_plugin({}, {})
local from = now
has(ask({query = "что угодно"}), "ничего не дал")
assert(now - from <= 11000, now - from)

-- 8. Direct answers.
ask = load_plugin({}, {{"cbr-xml-daily", [[{Date="2026-12-31T11:30:00+03:00",Valute={USD={Nominal=1,Value=83.0,Previous=82.08}}}]]}})
has(ask({query = "курс доллара сегодня"}), "Официальный курс ЦБ на 31.12.2026: 1 USD = 83.00")
ask = load_plugin({}, {{"coingecko", "{bitcoin={usd=100000,rub=8300000,usd_24h_change=-1.25}}"}})
has(ask({query = "сколько стоит биткоин"}), "100000 долларов, 8300000 рублей, за сутки -1.2")
-- Steam understands common names and countries.
local gta = [[{items={{id=3240220,name="Grand Theft Auto V Enhanced",price={currency="KZT",initial=1499900,final=749900}}}}]]
for _, query in ipairs({"Steam Казахстан GTA 5 Enhanced цена KZT", "SteamDB GTA V price Kazakhstan KZT Steam"}) do
  ask = load_plugin({}, {{"cc=kz", gta}})
  has(ask({query = query, kind = "web", period = "day"}), "Steam, Казахстан: Grand Theft Auto V Enhanced — 7499 тенге со скидкой, обычная цена 14999")
  assert(#calls == 1)
end
ask = load_plugin({}, {{"cc=us&term=gta%20v", [[{items={{id=1,name="GTA",price={currency="USD",initial=2999,final=1499}}}}]]}})
has(ask({query = "Steam GTA V price current US"}), "14.99 долл.")
-- Not sold in Russia: say so and give the Kazakhstan price.
ask = load_plugin({}, {{"storesearch/?l=russian&cc=ru", [[{items={{id=3240220,name="Grand Theft Auto V Enhanced"}}}]]},
  {"appdetails", [[{["3240220"]={data={is_free=false}}}]]}, {"cc=kz", gta}})
out = ask({query = "цена GTA 5 в Steam"})
has(out, "без цены") has(out, "В Казахстане: Grand Theft Auto V Enhanced — 7499 тенге")
ask = load_plugin({}, {{"storesearch", [[{items={{id=730,name="Counter-Strike 2"}}}]]}, {"appdetails", [[{["730"]={data={is_free=true}}}]]}})
has(ask({query = "сколько стоит Counter-Strike в стиме"}), "бесплатная")
-- Why a rate has grown is a question, not a lookup.
ask = load_plugin({}, {{"duckduckgo", result("Курс доллара", "https://a.ru/", "Доллар вырос из-за нефти")}})
has(ask({query = "почему вырос курс доллара"}), "из-за нефти")

-- 9. Empty and odd queries do not break the plugin.
ask = load_plugin({}, {})
for _, a in ipairs({{}, {query = ""}, {query = "?!"}, {query = ("я"):rep(300)}, {query = 5}}) do has(ask(a), "Нужен короткий запрос") end
has(ask(nil), "Нужен короткий запрос")
for _, l in ipairs(logs) do none(l, "угодно") end
print("ok")
