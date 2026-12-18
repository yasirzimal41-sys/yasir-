require "import"
import "android.app.*"
import "android.view.*"
import "android.widget.*"
import "android.content.*"
import "android.media.*"
import "android.os.*"
import "android.net.*"
import "android.speech.*"
import "android.location.*"
import "android.hardware.*"
import "java.io.*"
import "java.net.*"
import "java.util.*"
import "org.json.*"

pcall(function()
    if _G.PrayerMuslimzHandler and _G.PrayerMuslimzTimer then
        _G.PrayerMuslimzHandler.removeCallbacks(_G.PrayerMuslimzTimer)
    end
    if _G.PrayerMuslimzReceiver then
        service.unregisterReceiver(_G.PrayerMuslimzReceiver)
        _G.PrayerMuslimzReceiver = nil
    end
end)

local prefs = service.getSharedPreferences("Jieshuo_Prayer_Muslimz_V10_Prefs", Context.MODE_PRIVATE)
local editor = prefs.edit()

local function getSetting(k, def)
    if type(def) == "boolean" then return prefs.getBoolean(k, def)
    elseif type(def) == "number" then return prefs.getFloat(k, def)
    else return prefs.getString(k, def) end
end

local function saveSetting(k, v)
    if type(v) == "boolean" then editor.putBoolean(k, v)
    elseif type(v) == "number" then editor.putFloat(k, v)
    else editor.putString(k, tostring(v)) end
    editor.commit()
end

local function isJamaatOn()
    return getSetting("jamaat_alert_state", "off") == "on"
end

local function setJamaatOn(flag)
    saveSetting("jamaat_alert_state", flag and "on" or "off")
end

local function isRoman() return prefs.getString("ui_lang", "urdu") == "roman" end
local function L(u, r) return isRoman() and r or u end

local function getDefaultUserName()
    return L("محمد یاسر", "Muhammad Yasir")
end

local function sanitizeStoredName(rawName)
    local s = tostring(rawName or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if s == "" or s == "محمد یاسر" or string.lower(s) == "muhammad yasir" then
        return getDefaultUserName()
    end
    return s
end

local function isOnlineWithApiKey()
    local mode = getSetting("app_mode", "online")
    local key = tostring(getSetting("gemini_api_key", "")):gsub("%s+", "")
    return (mode == "online" and key ~= "")
end

local lastSpokenText, lastSpokenTime = "", 0
local function speak(text, forceNow)
    if not text or text == "" then return end
    local now = System.currentTimeMillis()
    if not forceNow and text == lastSpokenText and (now - lastSpokenTime) < 1200 then return end
    lastSpokenText, lastSpokenTime = text, now
    pcall(function() if service.stopSpeak then service.stopSpeak() end end)
    pcall(function() service.speak(text) end)
end

local rad, deg, sin, cos, tan, asin, acos, atan2, floor = math.rad, math.deg, math.sin, math.cos, math.tan, math.asin, math.acos, math.atan2, math.floor
local function fixAngle(a) a = a - 360.0 * floor(a / 360.0); return a < 0 and (a + 360.0) or a end
local function fixHour(a) a = a - 24.0 * floor(a / 24.0); return a < 0 and (a + 24.0) or a end

local function sunDeclAndEqt(jd)
    local D = jd - 2451545.0
    local g = fixAngle(357.529 + 0.98560028 * D)
    local q = fixAngle(280.459 + 0.98564736 * D)
    local L = fixAngle(q + 1.915 * sin(rad(g)) + 0.020 * sin(rad(2 * g)))
    local e = 23.439 - 0.00000036 * D
    local RA = deg(atan2(cos(rad(e)) * sin(rad(L)), cos(rad(L)))) / 15.0
    local decl = deg(asin(sin(rad(e)) * sin(rad(L))))
    local eqt = (q / 15.0) - RA
    while eqt > 12.0 do eqt = eqt - 24.0 end
    while eqt < -12.0 do eqt = eqt + 24.0 end
    return decl, eqt
end

local function hourAngleForZenith(jd, lat, angle)
    local decl, _ = sunDeclAndEqt(jd)
    local cosH = (-sin(rad(angle)) - sin(rad(decl)) * sin(rad(lat))) / (cos(rad(decl)) * cos(rad(lat)))
    cosH = math.max(-1.0, math.min(1.0, cosH))
    return deg(acos(cosH)) / 15.0
end

function calculatePrayerTimes()
    local cal = Calendar.getInstance()
    local y, m, d = cal.get(Calendar.YEAR), cal.get(Calendar.MONTH) + 1, cal.get(Calendar.DAY_OF_MONTH)
    local tz = cal.getTimeZone().getOffset(cal.getTimeInMillis()) / 3600000.0
    local lat = tonumber(getSetting("lat", "24.8607"))
    local lng = tonumber(getSetting("lng", "67.0011"))
    local sf = (getSetting("maslak", "Hanafi") == "Hanafi") and 2.0 or 1.0

    if m <= 2 then y = y - 1; m = m + 12 end
    local A = floor(y / 100)
    local jd0 = floor(365.25 * (y + 4716)) + floor(30.6001 * (m + 1)) + d + (2 - A + floor(A / 4)) - 1524.5
    local jdNoon = jd0 + 0.5 - (lng / 360.0)

    local _, eqt = sunDeclAndEqt(jdNoon)
    local solarNoonLocal = 12.0 - eqt + (tz - lng / 15.0)

    local fajrDiff = hourAngleForZenith(jdNoon - 0.25, lat, 18.0)
    local sunDiff = hourAngleForZenith(jdNoon, lat, 0.833)
    local ishaDiff = hourAngleForZenith(jdNoon + 0.25, lat, 18.0)

    local declAsr, _ = sunDeclAndEqt(jdNoon + 0.1)
    local asrAngle = -deg(math.atan(1.0 / (sf + tan(rad(math.abs(lat - declAsr))))))
    local asrDiff = hourAngleForZenith(jdNoon + 0.1, lat, asrAngle)

    local fajr = fixHour(solarNoonLocal - fajrDiff)
    local sunrise = fixHour(solarNoonLocal - sunDiff)
    local dhuhr = fixHour(solarNoonLocal + 0.033)
    local asr = fixHour(solarNoonLocal + asrDiff)
    local sunset = fixHour(solarNoonLocal + sunDiff)
    local maghrib = fixHour(sunset + 0.016)
    local isha = fixHour(solarNoonLocal + ishaDiff)

    local nightDur = (fajr + 24.0 - maghrib) % 24.0
    local sahriEnd = fixHour(fajr - 10/60)
    local sahriStart = fixHour(fajr - nightDur / 3.0)
    local ishraqStart = fixHour(sunrise + 15/60)
    local chashtStart = fixHour(sunrise + (dhuhr - sunrise)/2)
    local zawalStart = fixHour(solarNoonLocal - 10/60)
    local ishaEnd = fixHour(fajr - 10/60)
    local tahajjudStart = fixHour(fajr - nightDur / 3.0)

    return {
        Sahri = sahriEnd,
        SahriStart = sahriStart,
        SahriEnd = sahriEnd,
        Fajr = fajr,
        FajrEnd = sunrise,
        Sunrise = sunrise,
        Sunset = sunset,
        Ishraq = ishraqStart,
        IshraqEnd = chashtStart,
        Chasht = chashtStart,
        ChashtEnd = zawalStart,
        Dhuhr = dhuhr,
        DhuhrEnd = asr,
        Asr = asr,
        AsrEnd = sunset,
        Iftar = maghrib,
        IftarStart = maghrib,
        IftarEnd = isha,
        Maghrib = maghrib,
        MaghribEnd = isha,
        Isha = isha,
        IshaEnd = ishaEnd,
        Tahajjud = tahajjudStart,
        TahajjudEnd = sahriEnd
    }
end

local function getTodayIslamicAndEnglishDate()
    local cal = Calendar.getInstance()
    local gY, gM, gD, dow = cal.get(Calendar.YEAR), cal.get(Calendar.MONTH) + 1, cal.get(Calendar.DAY_OF_MONTH), cal.get(Calendar.DAY_OF_WEEK)
    local nowDecHour = cal.get(Calendar.HOUR_OF_DAY) + (cal.get(Calendar.MINUTE) / 60.0) + (cal.get(Calendar.SECOND) / 3600.0)
    local isAfterMaghrib = false
    pcall(function()
        local pt = calculatePrayerTimes()
        if pt and pt.Maghrib and nowDecHour >= pt.Maghrib then
            isAfterMaghrib = true
        end
    end)

    local dU = {"اتوار", "پیر", "منگل", "بدھ", "جمعرات", "جمعہ", "ہفتہ"}
    local dR = {"Itwaar", "Peer", "Mangal", "Budh", "Jumeraat", "Jummah", "Hafta"}
    local gMU = {"جنوری", "فروری", "مارچ", "اپریل", "مئی", "جون", "جولائی", "اگست", "ستمبر", "اکتوبر", "نومبر", "دسمبر"}
    local gMR = {"Janwari", "Farwari", "March", "April", "Mai", "June", "July", "August", "Sitambar", "Aktubar", "Nawambar", "Disambar"}
    local hMU = {"محرم الحرام", "صفر المظفر", "ربیع الاول", "ربیع الثانی", "جمادی الاولیٰ", "جمادی الثانیہ", "رجب المرجب", "شعبان المعظم", "رمضان المبارک", "شوال المکرم", "ذوالقعدہ", "ذوالحجہ"}
    local hMR = {"Muharram", "Safar", "Rabi-ul-Awwal", "Rabi-us-Sani", "Jumada-ul-Ula", "Jumada-us-Sani", "Rajab", "Shaban", "Ramadan", "Shawwal", "Zilqadah", "Zilhijjah"}

    local hCal = Calendar.getInstance()
    if isAfterMaghrib then
        hCal.add(Calendar.DAY_OF_MONTH, 1)
    end
    local y, m, d = hCal.get(Calendar.YEAR), hCal.get(Calendar.MONTH) + 1, hCal.get(Calendar.DAY_OF_MONTH)
    if m < 3 then y = y - 1; m = m + 12 end
    local a = math.floor(y / 100)
    local b = 2 - a + math.floor(a / 4)
    local jd = math.floor(365.25 * (y + 4716)) + math.floor(30.6001 * (m + 1)) + d + b - 1524
    local l = jd - 1948440 + 10632
    local n = math.floor((l - 1) / 10631)
    l = l - 10631 * n + 354
    local j = (math.floor((10985 - l) / 5316)) * (math.floor((50 * l) / 17719)) + (math.floor(l / 5670)) * (math.floor((43 * l) / 15238))
    l = l - (math.floor((30 - j) / 15)) * (math.floor((17719 * j) / 50)) - (math.floor(j / 16)) * (math.floor((15238 * j) / 43)) + 29
    local hM = math.max(1, math.min(12, math.floor((24 * l) / 709)))
    local hD = l - math.floor((709 * hM) / 24)
    local hY = 30 * n + j - 30

    local dayStr = isRoman() and dR[dow] or dU[dow]
    local engStr = isRoman() and (gD .. " " .. gMR[gM] .. " " .. gY .. " Eeswi") or (gD .. " " .. gMU[gM] .. " " .. gY .. " عیسوی")
    local hijStr = isRoman() and (hD .. " " .. hMR[hM] .. " " .. hY .. " Hijri") or (hD .. " " .. hMU[hM] .. " " .. hY .. " ہجری")
    return {
        day = dayStr, engDate = engStr, hijriDate = hijStr,
        fullBanner = L("آج " .. dayStr .. " | اسلامی تاریخ: " .. hijStr .. " | عیسوی تاریخ: " .. engStr,
                       "Aaj " .. dayStr .. " | Islami Tareekh: " .. hijStr .. " | Eeswi Tareekh: " .. engStr)
    }
end

local EXT_DIR = Environment.getExternalStorageDirectory().getAbsolutePath()
local BASE_DIR = EXT_DIR .. "/解说/Plugins/Prayer timing Muslimz/Audio/"
pcall(function() local d = File(BASE_DIR); if not d.exists() then d.mkdirs() end end)

local function syncSharedGhazaliAdhanToMp3()
    pcall(function()
        local destMp3 = File(BASE_DIR .. "adhan_mohammed_al_ghazali.mp3")
        if destMp3.exists() and destMp3.length() > 3000 then return end
        local candidates = {
            EXT_DIR .. "/Music/Most Beautiful Azan _ Emotional Azan _ Heart Soothing By Sheikh Mohammed Al Ghazali  _ AWAZ.m4a",
            EXT_DIR .. "/Music/Most Beautiful Azan _ Emotional Azan _ Heart Soothing By Sheikh Mohammed Al Ghazali _ AWAZ.m4a"
        }
        local srcFile = nil
        for _, p in ipairs(candidates) do
            local f = File(p)
            if f.exists() and f.length() > 3000 then srcFile = f; break end
        end
        if not srcFile then
            local mDir = File(EXT_DIR .. "/Music/")
            if mDir.exists() and mDir.isDirectory() then
                local fls = mDir.listFiles()
                if fls ~= nil then
                    for i = 0, fls.length - 1 do
                        local fn = string.lower(tostring(fls[i].getName()))
                        if string.find(fn, "ghazali") and fls[i].length() > 3000 then
                            srcFile = fls[i]
                            break
                        end
                    end
                end
            end
        end
        if srcFile then
            local inp = FileInputStream(srcFile.getAbsolutePath())
            local out = FileOutputStream(destMp3.getAbsolutePath())
            local buf = byte[8192]
            while true do
                local n = inp.read(buf)
                if n == -1 then break end
                out.write(buf, 0, n)
            end
            out.flush()
            out.close()
            inp.close()
        end
    end)
end
syncSharedGhazaliAdhanToMp3()

local ADHAN_CATALOG = {
    Hanafi = {
        {u="امیرِ دعوتِ اسلامی حضرت مولانا الیاس قادری صاحب کی اذان", r="Ameer-e-Dawat-e-Islami Hazrat Maulana Ilyas Qadri Sahab ki Adhan", urls={"https://www.islamcan.com/audio/adhan/azan3.mp3","https://media.blubrry.com/muslim_central_adhan/podcasts.qurancentral.com/adhan/azan-3.mp3","https://www.islamcan.com/audio/adhan/azan1.mp3"}, file="adhan_ilyas_qadri.mp3", kw={"ilyas","qadri","dawat"}},
        {u="شیخ محمد الغزالی کی خوبصورت اذان (دعوتِ اسلامی)", r="Sheikh Mohammed Al Ghazali ki Khubsurat Adhan (Dawat-e-Islami)", urls={"https://www.islamcan.com/audio/adhan/azan3.mp3","https://www.islamcan.com/audio/adhan/azan1.mp3"}, file="adhan_mohammed_al_ghazali.mp3", kw={"ghazali","mohammed al ghazali","most beautiful azan"}},
        {u="مکہ مکرمہ میں دی جانے والی اذان", r="Makkah Mukarramah mein di jane wali Adhan", urls={"https://www.islamcan.com/audio/adhan/azan1.mp3","https://www.islamcan.com/audio/adhan/azan7.mp3"}, file="adhan_makkah.mp3", kw={"makkah","mecca","haram"}},
        {u="مدینہ منورہ میں دی جانے والی اذان", r="Madinah Munawwarah mein di jane wali Adhan", urls={"https://www.islamcan.com/audio/adhan/azan2.mp3","https://www.islamcan.com/audio/adhan/azan8.mp3"}, file="adhan_madinah.mp3", kw={"madinah","madina","nabawi"}},
        {u="جامع مسجد برصغیر طرزِ اذان", r="Jamia Masjid Subcontinent Tarz-e-Adhan", urls={"https://www.islamcan.com/audio/adhan/azan4.mp3","https://www.islamcan.com/audio/adhan/azan9.mp3"}, file="adhan_hanafi_subcontinent.mp3", kw={"jamia","hanafi"}}
    },
    Shafi = {
        {u="مکہ مکرمہ میں دی جانے والی اذان", r="Makkah Mukarramah mein di jane wali Adhan", urls={"https://www.islamcan.com/audio/adhan/azan1.mp3","https://www.islamcan.com/audio/adhan/azan7.mp3"}, file="adhan_makkah.mp3", kw={"makkah","mecca"}},
        {u="مدینہ منورہ میں دی جانے والی اذان", r="Madinah Munawwarah mein di jane wali Adhan", urls={"https://www.islamcan.com/audio/adhan/azan2.mp3","https://www.islamcan.com/audio/adhan/azan8.mp3"}, file="adhan_madinah.mp3", kw={"madinah","madina"}},
        {u="قاری مشاری راشد العفاسی کی اذان", r="Qari Mishary Rashid Alafasy ki Adhan", urls={"https://www.islamcan.com/audio/adhan/azan4.mp3","https://www.islamcan.com/audio/adhan/azan10.mp3"}, file="adhan_shafi_mishary.mp3", kw={"mishary","alafasy"}}
    },
    Maliki = {
        {u="مکہ مکرمہ میں دی جانے والی اذان", r="Makkah Mukarramah mein di jane wali Adhan", urls={"https://www.islamcan.com/audio/adhan/azan1.mp3","https://www.islamcan.com/audio/adhan/azan7.mp3"}, file="adhan_makkah.mp3", kw={"makkah","mecca"}},
        {u="مدینہ منورہ میں دی جانے والی اذان", r="Madinah Munawwarah mein di jane wali Adhan", urls={"https://www.islamcan.com/audio/adhan/azan2.mp3","https://www.islamcan.com/audio/adhan/azan8.mp3"}, file="adhan_madinah.mp3", kw={"madinah","madina"}},
        {u="مغربی و مراکش طرزِ اذان", r="Maghribi aur Marakash Tarz-e-Adhan", urls={"https://www.islamcan.com/audio/adhan/azan5.mp3","https://www.islamcan.com/audio/adhan/azan11.mp3"}, file="adhan_maliki_maghribi.mp3", kw={"maghribi","morocco"}}
    },
    Hanbali = {
        {u="مکہ مکرمہ میں دی جانے والی اذان", r="Makkah Mukarramah mein di jane wali Adhan", urls={"https://www.islamcan.com/audio/adhan/azan1.mp3","https://www.islamcan.com/audio/adhan/azan7.mp3"}, file="adhan_makkah.mp3", kw={"makkah","mecca"}},
        {u="مدینہ منورہ میں دی جانے والی اذان", r="Madinah Munawwarah mein di jane wali Adhan", urls={"https://www.islamcan.com/audio/adhan/azan2.mp3","https://www.islamcan.com/audio/adhan/azan8.mp3"}, file="adhan_madinah.mp3", kw={"madinah","madina"}},
        {u="شیخ ناصر القطامی کی اذان", r="Sheikh Nasser Al Qatami ki Adhan", urls={"https://www.islamcan.com/audio/adhan/azan6.mp3","https://www.islamcan.com/audio/adhan/azan12.mp3"}, file="adhan_hanbali_qatami.mp3", kw={"qatami","nasser"}}
    }
}

local MASLAK_SUB_OPTIONS = {
    Hanafi = {{key="hanafi_barelvi",u="بریلوی",r="Barelvi"},{key="hanafi_dawat_islami",u="دعوتِ اسلامی",r="Dawat-e-Islami"},{key="hanafi_deobandi",u="دیوبندی",r="Deobandi"}},
    Shafi = {{key="shafi_general",u="شافعی (جمہور)",r="Shafi (Jumhoor)"},{key="shafi_ashari",u="شافعی اشعری",r="Shafi Ashari"},{key="shafi_hadith",u="شافعی اہلِ حدیث",r="Shafi Ahl-e-Hadith"}},
    Maliki = {{key="maliki_maghribi",u="مالکی مغربی",r="Maliki Maghribi"},{key="maliki_madani",u="مالکی مدنی",r="Maliki Madani"},{key="maliki_afriqi",u="مالکی افریقی",r="Maliki Afriqi"}},
    Hanbali = {{key="hanbali_general",u="حنبلی (جمہور)",r="Hanbali (Jumhoor)"},{key="hanbali_athari",u="حنبلی اثری",r="Hanbali Athari"},{key="hanbali_salafi",u="حنبلی سلفی",r="Hanbali Salafi"}}
}

local PAKISTAN_PROVINCES = {
    {u="سندھ", r="Sindh", cities={
        {u="کراچی",r="Karachi",lat="24.8607",lng="67.0011"},{u="حیدرآباد",r="Hyderabad",lat="25.3960",lng="68.3578"},
        {u="سکھر",r="Sukkur",lat="27.7052",lng="68.8574"},{u="لاڑکانہ",r="Larkana",lat="27.5570",lng="68.2028"},
        {u="نوابشاہ",r="Nawabshah",lat="26.2442",lng="68.4100"},{u="میرپورخاص",r="Mirpur Khas",lat="25.5276",lng="69.0159"},
        {u="جیکب آباد",r="Jacobabad",lat="28.2819",lng="68.4376"},{u="شکارپور",r="Shikarpur",lat="27.9570",lng="68.6379"},
        {u="خیرپور",r="Khairpur",lat="27.5295",lng="68.7592"},{u="دادو",r="Dadu",lat="26.7341",lng="67.7795"},
        {u="ٹھٹہ",r="Thatta",lat="24.7475",lng="67.9235"},{u="بدین",r="Badin",lat="24.6560",lng="68.8370"},
        {u="ٹنڈو آدم",r="Tando Adam",lat="25.7682",lng="68.6620"},{u="عمرکوٹ",r="Umerkot",lat="25.3616",lng="69.7362"},
        {u="سانگھڑ",r="Sanghar",lat="26.0466",lng="68.9481"},{u="گھوٹکی",r="Ghotki",lat="28.0060",lng="69.3161"},
        {u="مٹھی",r="Mithi",lat="24.7400",lng="69.8000"}
    }},
    {u="پنجاب", r="Punjab", cities={
        {u="لاہور",r="Lahore",lat="31.5204",lng="74.3587"},{u="فیصل آباد",r="Faisalabad",lat="31.4504",lng="73.1350"},
        {u="راولپنڈی",r="Rawalpindi",lat="33.5651",lng="73.0169"},{u="ملتان",r="Multan",lat="30.1575",lng="71.5249"},
        {u="گوجرانوالہ",r="Gujranwala",lat="32.1877",lng="74.1945"},{u="سیالکوٹ",r="Sialkot",lat="32.4945",lng="74.5229"},
        {u="بہاولپور",r="Bahawalpur",lat="29.3544",lng="71.6911"},{u="سرگودھا",r="Sargodha",lat="32.0740",lng="72.6861"},
        {u="ساہیوال",r="Sahiwal",lat="30.6682",lng="73.1114"},{u="شیخوپورہ",r="Sheikhupura",lat="31.7167",lng="73.9850"},
        {u="رحیم یار خان",r="Rahim Yar Khan",lat="28.4212",lng="70.2989"},{u="جھنگ",r="Jhang",lat="31.2781",lng="72.3317"},
        {u="ڈیرہ غازی خان",r="Dera Ghazi Khan",lat="30.0489",lng="70.6455"},{u="گجرات",r="Gujrat",lat="32.5731",lng="74.0750"},
        {u="قصور",r="Kasur",lat="31.1179",lng="74.4408"},{u="اوکاڑہ",r="Okara",lat="30.8138",lng="73.4534"},
        {u="چنیوٹ",r="Chiniot",lat="31.7292",lng="72.9822"},{u="جہلم",r="Jhelum",lat="32.9425",lng="73.7257"},
        {u="حافظ آباد",r="Hafizabad",lat="32.0712",lng="73.6895"},{u="مظفرگڑھ",r="Muzaffargarh",lat="30.0736",lng="71.1805"},
        {u="خانیوال",r="Khanewal",lat="30.3017",lng="71.9321"},{u="بہاولنگر",r="Bahawalnagar",lat="29.9987",lng="73.2536"},
        {u="چکوال",r="Chakwal",lat="32.9328",lng="72.8630"},{u="اٹک",r="Attock",lat="33.7660",lng="72.3609"},
        {u="میانوالی",r="Mianwali",lat="32.5839",lng="71.5370"},{u="وہاڑی",r="Vehari",lat="30.0452",lng="72.3489"},
        {u="پاکپتن",r="Pakpattan",lat="30.3573",lng="73.3827"},{u="لودھراں",r="Lodhran",lat="29.5467",lng="71.6333"},
        {u="راجن پور",r="Rajanpur",lat="29.1044",lng="70.3301"},{u="نارووال",r="Narowal",lat="32.1014",lng="74.8730"},
        {u="منڈی بہاؤالدین",r="Mandi Bahauddin",lat="32.5870",lng="73.4912"},{u="ٹوبہ ٹیک سنگھ",r="Toba Tek Singh",lat="30.9709",lng="72.4826"},
        {u="بھکر",r="Bhakkar",lat="31.6333",lng="71.0667"},{u="خوشاب",r="Khushab",lat="32.2955",lng="72.3489"},
        {u="لیہ",r="Layyah",lat="30.9693",lng="70.9428"},{u="ننکانہ صاحب",r="Nankana Sahib",lat="31.4492",lng="73.7125"}
    }},
    {u="خیبر پختونخوا", r="Khyber Pakhtunkhwa", cities={
        {u="پشاور",r="Peshawar",lat="34.0151",lng="71.5249"},{u="مردان",r="Mardan",lat="34.1986",lng="72.0404"},
        {u="مینگورہ (سوات)",r="Mingora (Swat)",lat="34.7717",lng="72.3602"},{u="ایبٹ آباد",r="Abbottabad",lat="34.1688",lng="73.2215"},
        {u="کوہاٹ",r="Kohat",lat="33.5889",lng="71.4429"},{u="ڈیرہ اسماعیل خان",r="Dera Ismail Khan",lat="31.8626",lng="70.9019"},
        {u="نوشہرہ",r="Nowshera",lat="34.0105",lng="71.9876"},{u="صوابی",r="Swabi",lat="34.1241",lng="72.4613"},
        {u="چارسدہ",r="Charsadda",lat="34.1495",lng="71.7428"},{u="مانسہرہ",r="Mansehra",lat="34.3313",lng="73.1980"},
        {u="بنوں",r="Bannu",lat="32.9861",lng="70.6042"},{u="ہری پور",r="Haripur",lat="33.9946",lng="72.9106"},
        {u="ٹانک",r="Tank",lat="32.2162",lng="70.3894"},{u="لکی مروت",r="Lakki Marwat",lat="32.6079",lng="70.9114"},
        {u="کرک",r="Karak",lat="33.1105",lng="71.0914"},{u="ہنگو",r="Hangu",lat="33.5319",lng="71.0595"},
        {u="تیمرگرہ",r="Timergara",lat="34.8260",lng="71.8442"},{u="چترال",r="Chitral",lat="35.8518",lng="71.7864"},
        {u="بٹگرام",r="Battagram",lat="34.6772",lng="73.0233"},{u="شانگلہ",r="Shangla",lat="34.8872",lng="72.7570"},
        {u="بونیر",r="Buner",lat="34.3943",lng="72.6151"},{u="باجوڑ",r="Bajaur",lat="34.7865",lng="71.5249"},
        {u="مہمند",r="Mohmand",lat="34.5356",lng="71.2874"},{u="خیبر (لنڈی کوتل)",r="Landi Kotal",lat="34.0988",lng="71.1411"},
        {u="کرم (پاڑاچنار)",r="Parachinar",lat="33.8992",lng="70.1008"},{u="اورکزئی",r="Orakzai",lat="33.6671",lng="70.9547"},
        {u="شمالی وزیرستان",r="Miranshah",lat="32.9967",lng="70.0711"},{u="جنوبی وزیرستان",r="Wana",lat="32.3061",lng="69.5701"}
    }},
    {u="بلوچستان", r="Balochistan", cities={
        {u="کوئٹہ",r="Quetta",lat="30.1798",lng="66.9750"},{u="تربت",r="Turbat",lat="26.0031",lng="63.0544"},
        {u="خضدار",r="Khuzdar",lat="27.8120",lng="66.6106"},{u="حب",r="Hub",lat="25.0245",lng="66.8936"},
        {u="چمن",r="Chaman",lat="30.9210",lng="66.4597"},{u="گوادر",r="Gwadar",lat="25.1264",lng="62.3225"},
        {u="سبی",r="Sibi",lat="29.5430",lng="67.8773"},{u="ژوب",r="Zhob",lat="31.3417",lng="69.4486"},
        {u="ڈیرہ مراد جمالی",r="Dera Murad Jamali",lat="28.5466",lng="68.2231"},{u="ڈیرہ اللہ یار",r="Dera Allah Yar",lat="28.3735",lng="68.3508"},
        {u="اوستہ محمد",r="Usta Muhammad",lat="28.1794",lng="68.0445"},{u="لورالائی",r="Loralai",lat="30.3705",lng="68.5979"},
        {u="پسنی",r="Pasni",lat="25.2631",lng="63.4710"},{u="پنجگور",r="Panjgur",lat="26.9719",lng="64.0944"},
        {u="قلات",r="Kalat",lat="29.0266",lng="66.5936"},{u="مستونگ",r="Mastung",lat="29.7997",lng="66.8455"},
        {u="نوشکی",r="Nushki",lat="29.5527",lng="66.0229"},{u="خاران",r="Kharan",lat="28.5833",lng="65.4167"},
        {u="زیارت",r="Ziarat",lat="30.3824",lng="67.7256"},{u="پشین",r="Pishin",lat="30.5803",lng="66.9961"},
        {u="قلعہ عبداللہ",r="Qilla Abdullah",lat="30.7280",lng="66.6612"},{u="قلعہ سیف اللہ",r="Qilla Saifullah",lat="30.7008",lng="68.3598"},
        {u="بارکھان",r="Barkhan",lat="29.8977",lng="69.5256"},{u="موسیٰ خیل",r="Musakhel",lat="30.8594",lng="69.8221"},
        {u="آواران",r="Awaran",lat="26.4568",lng="65.2314"},{u="واشک",r="Washuk",lat="27.7347",lng="64.7608"},
        {u="دالبندین",r="Dalbandin",lat="28.8885",lng="64.4062"},{u="لسبیلہ (اوتھل)",r="Uthal",lat="25.8072",lng="66.6219"},
        {u="جھل مگسی",r="Jhal Magsi",lat="28.5503",lng="67.5003"},{u="صحبت پور",r="Sohbatpur",lat="28.5200",lng="68.5430"},
        {u="ہرنائی",r="Harnai",lat="30.1005",lng="67.9374"},{u="کوہلو",r="Kohlu",lat="29.8965",lng="69.2532"},
        {u="ڈیرہ بگٹی",r="Dera Bugti",lat="29.0362",lng="69.1585"},{u="شیرانی",r="Sherani",lat="31.5419",lng="69.7267"}
    }},
    {u="اسلام آباد (وفاقی دارالحکومت)", r="Islamabad Capital Territory", cities={
        {u="اسلام آباد",r="Islamabad",lat="33.6844",lng="73.0479"}
    }},
    {u="گلگت بلتستان", r="Gilgit-Baltistan", cities={
        {u="گلگت",r="Gilgit",lat="35.9208",lng="74.3144"},{u="سکردو",r="Skardu",lat="35.2971",lng="75.6333"},
        {u="چلاس",r="Chilas",lat="35.4206",lng="74.0967"},{u="ہنزہ",r="Hunza",lat="36.3167",lng="74.6500"},
        {u="نگر",r="Nagar",lat="36.2750",lng="74.5167"},{u="غذر",r="Gahkuch",lat="36.1768",lng="73.7638"},
        {u="استور",r="Astore",lat="35.3667",lng="74.8500"},{u="گانچھے",r="Khaplu",lat="35.1611",lng="76.3319"},
        {u="شگر",r="Shigar",lat="35.4250",lng="75.7319"},{u="کھرمنگ",r="Kharmang",lat="34.9333",lng="76.2167"}
    }},
    {u="آزاد جموں و کشمیر", r="Azad Jammu and Kashmir", cities={
        {u="مظفرآباد",r="Muzaffarabad",lat="34.3700",lng="73.4711"},{u="میرپور",r="Mirpur",lat="33.1480",lng="73.7518"},
        {u="راولاکوٹ",r="Rawalakot",lat="33.8578",lng="73.7604"},{u="کوٹلی",r="Kotli",lat="33.5184",lng="73.9022"},
        {u="بھمبر",r="Bhimber",lat="32.9746",lng="74.0781"},{u="باغ",r="Bagh",lat="33.9803",lng="73.7747"},
        {u="پلندری",r="Pallandri",lat="33.7145",lng="73.6860"},{u="ہٹیاں بالا",r="Hattian Bala",lat="34.1691",lng="73.7432"},
        {u="حویلی",r="Haveli",lat="33.8833",lng="74.1000"},{u="نیلم (اٹھمقام)",r="Athmuqam",lat="34.5876",lng="73.9073"}
    }}
}

local function resolveLocalAdhanFile(entry)
    syncSharedGhazaliAdhanToMp3()
    local directFile = File(BASE_DIR .. entry.file)
    if directFile.exists() and directFile.length() > 3000 then return directFile.getAbsolutePath() end
    local dirs = {BASE_DIR, EXT_DIR .. "/解说/Plugins/Prayer timing Muslimz/", EXT_DIR .. "/Music/", EXT_DIR .. "/Download/"}
    for _, dp in ipairs(dirs) do
        local dir = File(dp)
        if dir.exists() and dir.isDirectory() then
            local files = dir.listFiles()
            if files ~= nil then
                for i = 0, files.length - 1 do
                    local f = files[i]
                    if f.isFile() and f.length() > 3000 then
                        local fn = string.lower(tostring(f.getName()))
                        if fn == string.lower(entry.file) then return f.getAbsolutePath() end
                        for _, k in ipairs(entry.kw or {}) do
                            if string.find(fn, k) then return f.getAbsolutePath() end
                        end
                    end
                end
            end
        end
    end
    return nil
end

local function downloadEntrySilently(entry)
    local dest = File(BASE_DIR .. entry.file)
    if dest.exists() and dest.length() > 3000 then return true end
    for _, u in ipairs(entry.urls or {}) do
        local ok = pcall(function()
            local conn = URL(u).openConnection()
            conn.setInstanceFollowRedirects(true)
            conn.setConnectTimeout(8000)
            conn.setReadTimeout(10000)
            if conn.getResponseCode() >= 200 and conn.getResponseCode() < 400 then
                local inp = BufferedInputStream(conn.getInputStream())
                local tmp = File(BASE_DIR .. entry.file .. ".tmp")
                local out = FileOutputStream(tmp.getAbsolutePath())
                local buf = byte[4096]
                local tot, n = 0, 0
                while true do
                    n = inp.read(buf)
                    if n == -1 then break end
                    out.write(buf, 0, n)
                    tot = tot + n
                end
                out.flush(); out.close(); inp.close()
                if tot > 3000 then
                    if dest.exists() then dest.delete() end
                    tmp.renameTo(dest)
                else tmp.delete(); error("small") end
            else error("http") end
        end)
        if ok and dest.exists() and dest.length() > 3000 then return true end
    end
    return false
end

local isDownloading = false
local function autoEnsureAllAdhans()
    syncSharedGhazaliAdhanToMp3()
    if isDownloading then return end
    isDownloading = true
    Thread(Runnable{ run = function()
        pcall(function()
            local done = {}
            for _, list in pairs(ADHAN_CATALOG) do
                for _, e in ipairs(list) do
                    if not done[e.file] then done[e.file] = true; downloadEntrySilently(e) end
                end
            end
        end)
        isDownloading = false
    end }).start()
end

local function getSelectedAdhanEntry()
    local m = getSetting("maslak", "Hanafi")
    local list = ADHAN_CATALOG[m] or ADHAN_CATALOG["Hanafi"]
    local idx = tonumber(getSetting("selected_adhan_idx_" .. m, "1")) or 1
    if idx < 1 or idx > #list then idx = 1 end
    return list[idx]
end

local isAlarmRinging, mediaPlayer = false, nil
local handler = Handler(Looper.getMainLooper())
_G.PrayerMuslimzHandler = handler

local mainDialog, mainAdapter, headerTextView, settingsDialog, settingsAdapter = nil, nil, nil, nil, nil
local volWatcher, lastAlarmVol, lastMusicVol = nil, -1, -1

local wakeLock = nil
local function acquireWakeLockMs(ms)
    pcall(function()
        local pm = service.getSystemService(Context.POWER_SERVICE)
        if pm then
            if not wakeLock then
                wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "PrayerMuslimz:BackgroundWakeLock")
                wakeLock.setReferenceCounted(false)
            end
            wakeLock.acquire(ms or 30000)
        end
    end)
end

local function closeDialogAndGoHome()
    pcall(function() if settingsDialog and settingsDialog.isShowing() then settingsDialog.dismiss() end end)
    pcall(function() if mainDialog and mainDialog.isShowing() then mainDialog.dismiss() end end)
    handler.postDelayed(Runnable{ run = function()
        pcall(function()
            local i = Intent(Intent.ACTION_MAIN)
            i.addCategory(Intent.CATEGORY_HOME)
            i.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            service.startActivity(i)
        end)
    end }, 200)
end

local function dismissAllDialogsWithoutShowing()
    pcall(function() if settingsDialog and settingsDialog.isShowing() then settingsDialog.dismiss() end end)
    pcall(function() if mainDialog and mainDialog.isShowing() then mainDialog.dismiss() end end)
end

local function showSavedWithCloseDialog()
    local msg = L("تمام سیٹنگز محفوظ کر لی گئی ہیں", "Tamam settings mehfooz kar li gayi hain")
    speak(msg, true)
    pcall(function()
        local b = AlertDialog.Builder(service)
        b.setTitle(L("سیٹنگز محفوظ", "Settings Mehfooz"))
        b.setMessage(msg)
        b.setCancelable(false)
        b.setPositiveButton(L("کلوز", "Close"), DialogInterface.OnClickListener{ onClick = function(d)
            pcall(function() d.dismiss() end)
            speak(L("کلوز کر دیا گیا", "Close kar diya gaya"), true)
            closeDialogAndGoHome()
        end })
        local dlg = b.create()
        pcall(function()
            local w = dlg.getWindow()
            if w then w.setType((Build.VERSION.SDK_INT >= 26) and 2032 or 2003) end
        end)
        dlg.show()
    end)
end

local stopAllAlerts
local function boostVolumeToMax()
    pcall(function()
        local am = service.getSystemService(Context.AUDIO_SERVICE)
        if am then
            local streams = {
                AudioManager.STREAM_ALARM,
                AudioManager.STREAM_MUSIC,
                AudioManager.STREAM_NOTIFICATION,
                AudioManager.STREAM_RING,
                AudioManager.STREAM_SYSTEM
            }
            for _, st in ipairs(streams) do
                pcall(function()
                    local maxV = am.getStreamMaxVolume(st)
                    if maxV and maxV > 0 then
                        am.setStreamVolume(st, maxV, 0)
                    end
                end)
            end
            lastAlarmVol = am.getStreamVolume(AudioManager.STREAM_ALARM)
            lastMusicVol = am.getStreamVolume(AudioManager.STREAM_MUSIC)
        end
    end)
end

local function startVolumeKeyWatcher()
    if volWatcher then pcall(function() handler.removeCallbacks(volWatcher) end) end
    pcall(function()
        local am = service.getSystemService(Context.AUDIO_SERVICE)
        if am then
            lastAlarmVol = am.getStreamVolume(AudioManager.STREAM_ALARM)
            lastMusicVol = am.getStreamVolume(AudioManager.STREAM_MUSIC)
        end
    end)
    volWatcher = Runnable{ run = function()
        if not isAlarmRinging and mediaPlayer == nil then return end
        local changed = false
        pcall(function()
            local am = service.getSystemService(Context.AUDIO_SERVICE)
            if am then
                if (lastAlarmVol ~= -1 and am.getStreamVolume(AudioManager.STREAM_ALARM) ~= lastAlarmVol)
                or (lastMusicVol ~= -1 and am.getStreamVolume(AudioManager.STREAM_MUSIC) ~= lastMusicVol) then
                    changed = true
                end
            end
        end)
        if changed then
            if stopAllAlerts then stopAllAlerts() end
            dismissAllDialogsWithoutShowing()
            speak(L("اذان اور الارم بند کر دیے گئے ہیں۔", "Adhan aur alarm band kar diye gaye hain."), true)
            return
        end
        handler.postDelayed(volWatcher, 200)
    end }
    handler.postDelayed(volWatcher, 350)
end

local function attachVolumeKeyListener(dlg)
    pcall(function()
        if not dlg then return end
        dlg.setOnKeyListener(DialogInterface.OnKeyListener{
            onKey = function(d, keyCode, event)
                if (keyCode == KeyEvent.KEYCODE_VOLUME_UP or keyCode == KeyEvent.KEYCODE_VOLUME_DOWN) and (isAlarmRinging or mediaPlayer ~= nil) then
                    if event.getAction() == KeyEvent.ACTION_DOWN then
                        if stopAllAlerts then stopAllAlerts() end
                        dismissAllDialogsWithoutShowing()
                        speak(L("اذان اور الارم بند کر دیے گئے ہیں۔", "Adhan aur alarm band kar diye gaye hain."), true)
                    end
                    return true
                end
                return false
            end
        })
    end)
end

local function getDisplayCityNameFromRaw(rawName)
    local s = tostring(rawName or "")
    local useRoman = isRoman()
    for _, p in ipairs(PAKISTAN_PROVINCES) do
        for _, c in ipairs(p.cities) do
            if string.lower(c.r) == string.lower(s) or c.u == s then
                return useRoman and c.r or c.u
            end
        end
    end
    local extraCities = {
        {u="مکہ مکرمہ", r="Makkah Mukarramah"},
        {u="مدینہ منورہ", r="Madinah Munawwarah"},
        {u="لاہور", r="Lahore"},
        {u="کراچی", r="Karachi"},
        {u="اسلام آباد", r="Islamabad"},
        {u="پشاور", r="Peshawar"},
        {u="کوئٹہ", r="Quetta"}
    }
    for _, ec in ipairs(extraCities) do
        if string.lower(ec.r) == string.lower(s) or ec.u == s then
            return useRoman and ec.r or ec.u
        end
    end
    return useRoman and s or (s == "Karachi" and "کراچی" or s)
end

local function autoDetectLocation(silent, cb)
    if getSetting("app_mode", "online") == "offline" then
        if cb then cb() end
        return
    end
    Thread(Runnable{ run = function()
        pcall(function()
            local conn = URL("http://ip-api.com/json/").openConnection()
            conn.setConnectTimeout(4500)
            local r = BufferedReader(InputStreamReader(conn.getInputStream()))
            local line, resp = "", ""
            while true do line = r.readLine(); if not line then break end; resp = resp .. line end
            r.close()
            local j = JSONObject(resp)
            if j.getString("status") == "success" then
                saveSetting("lat", tostring(j.getDouble("lat")))
                saveSetting("lng", tostring(j.getDouble("lon")))
                local rawCity = j.getString("city")
                saveSetting("city_name", rawCity)
                if not silent then
                    speak(L("لوکیشن اپ ڈیٹ ہو گئی: ", "Location update ho gayi: ") .. getDisplayCityNameFromRaw(rawCity), true)
                end
            end
        end)
        if cb then handler.post(Runnable{ run = cb }) end
    end }).start()
end

local function announceQiblaDirection()
    local lat = tonumber(getSetting("lat", "24.8607"))
    local lng = tonumber(getSetting("lng", "67.0011"))
    local kLat, kLng = math.rad(21.4225), math.rad(39.8262)
    local uLat, uLng = math.rad(lat), math.rad(lng)
    local dLng = kLng - uLng
    local y = math.sin(dLng) * math.cos(kLat)
    local x = math.cos(uLat) * math.sin(kLat) - math.sin(uLat) * math.cos(kLat) * math.cos(dLng)
    local qAngle = (math.deg(math.atan2(y, x)) + 360.0) % 360.0

    local sm = service.getSystemService(Context.SENSOR_SERVICE)
    if not sm then
        speak(L("آپ کے شہر سے قبلہ شمال سے " .. math.floor(qAngle + 0.5) .. " ڈگری کی طرف ہے۔", "Aap ke shehar se Qibla shumaal se " .. math.floor(qAngle + 0.5) .. " degree ki taraf hai."), true)
        return
    end
    local done, listener = false, nil
    local function finish(az)
        if done then return end
        done = true
        pcall(function() sm.unregisterListener(listener) end)
        local diff = (qAngle - az + 360.0) % 360.0
        if diff <= 15 or diff >= 345 then speak(L("قبلہ آپ کے بالکل سامنے ہے۔", "Qibla aap ke bilkul samne hai."), true)
        elseif diff <= 135 then speak(L("قبلہ آپ کی دائیں طرف ہے، " .. math.floor(diff + 0.5) .. " ڈگری دائیں جانب مڑیں۔", "Qibla aap ki dayein taraf hai, " .. math.floor(diff + 0.5) .. " degree dayein murein."), true)
        elseif diff >= 225 then speak(L("قبلہ آپ کی بائیں طرف ہے، " .. math.floor((360 - diff) + 0.5) .. " ڈگری بائیں جانب مڑیں۔", "Qibla aap ki bayein taraf hai, " .. math.floor((360 - diff) + 0.5) .. " degree bayein murein."), true)
        else speak(L("قبلہ آپ کے بالکل پیچھے کی طرف ہے، پیچھے مڑ جائیں۔", "Qibla aap ke bilkul peeche ki taraf hai, peeche mur jayein."), true) end
    end
    handler.postDelayed(Runnable{ run = function()
        if not done then
            done = true
            pcall(function() sm.unregisterListener(listener) end)
            speak(L("آپ کے شہر سے قبلہ شمال سے " .. math.floor(qAngle + 0.5) .. " ڈگری مغرب کی طرف ہے۔", "Aap ke shehar se Qibla shumaal se " .. math.floor(qAngle + 0.5) .. " degree maghrib ki taraf hai."), true)
        end
    end }, 1500)
    pcall(function()
        local rot = sm.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
        listener = SensorEventListener{
            onSensorChanged = function(ev)
                if done then return end
                local rm, ori = float[9], float[3]
                SensorManager.getRotationMatrixFromVector(rm, ev.values)
                SensorManager.getOrientation(rm, ori)
                finish((math.deg(ori[0]) + 360.0) % 360.0)
            end,
            onAccuracyChanged = function(s, a) end
        }
        if rot then sm.registerListener(listener, rot, SensorManager.SENSOR_DELAY_FASTEST) end
    end)
end

local function startVoiceRecognition(promptMsg, cb, collectAllMatches)
    pcall(function() if service.stopSpeak then service.stopSpeak() end end)
    handler.postDelayed(Runnable{ run = function()
        local ok = pcall(function()
            if not SpeechRecognizer.isRecognitionAvailable(service) then
                speak(L("وائس ان پٹ دستیاب نہیں ہے۔", "Voice input dastiyab nahi hai."), true)
                return
            end
            pcall(function() if service.stopSpeak then service.stopSpeak() end end)
            local sr = SpeechRecognizer.createSpeechRecognizer(service)
            local intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
            intent.putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            local sttLang = isRoman() and "en-US" or "ur-PK"
            intent.putExtra(RecognizerIntent.EXTRA_LANGUAGE, sttLang)
            intent.putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            intent.putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 10)
            local lastPartial = ""
            local handled = false

            local function extractTextFromBundle(bundle)
                if not bundle then return "" end
                local m = bundle.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                if m and m.size() > 0 then
                    if collectAllMatches then
                        local parts = {}
                        for idx = 0, m.size() - 1 do
                            table.insert(parts, tostring(m.get(idx)))
                        end
                        return table.concat(parts, " | ")
                    else
                        return tostring(m.get(0))
                    end
                end
                return ""
            end

            sr.setRecognitionListener(RecognitionListener{
                onReadyForSpeech = function()
                    if promptMsg and promptMsg ~= "" then
                        speak(promptMsg, true)
                    end
                end,
                onBeginningOfSpeech = function() end,
                onRmsChanged = function() end,
                onBufferReceived = function() end,
                onEndOfSpeech = function() end,
                onError = function()
                    if handled then return end
                    handled = true
                    pcall(function() sr.destroy() end)
                    if lastPartial ~= "" then
                        if cb then cb(lastPartial) end
                    else
                        speak(L("آواز واضح سنائی نہیں دی، دوبارہ کوشش کریں۔", "Awaz wazeh sunai nahi di, dobara koshish karein."), true)
                        if cb then cb(nil) end
                    end
                end,
                onResults = function(res)
                    if handled then return end
                    handled = true
                    local txt = ""
                    pcall(function() txt = extractTextFromBundle(res) end)
                    if txt == "" then txt = lastPartial end
                    pcall(function() sr.destroy() end)
                    if cb then cb(txt ~= "" and txt or nil) end
                end,
                onPartialResults = function(partial)
                    pcall(function()
                        local pt = extractTextFromBundle(partial)
                        if pt ~= "" then lastPartial = pt end
                    end)
                end,
                onEvent = function() end
            })
            sr.startListening(intent)
        end)
        if not ok then speak(L("مائیکروفون شروع کرنے میں مسئلہ پیش آیا۔", "Microphone shuru karne mein masla pesh aaya."), true) end
    end }, 250)
end

stopAllAlerts = function()
    isAlarmRinging = false
    if volWatcher then pcall(function() handler.removeCallbacks(volWatcher) end) end
    pcall(function()
        if mediaPlayer then
            if mediaPlayer.isPlaying() then mediaPlayer.stop() end
            mediaPlayer.release()
            mediaPlayer = nil
        end
    end)
end

local function playAlarmBellFallback()
    isAlarmRinging = true
    acquireWakeLockMs(20000)
    startVolumeKeyWatcher()
    Thread(Runnable{ run = function()
        pcall(function()
            local tg = ToneGenerator(AudioManager.STREAM_ALARM, 100)
            for i = 1, 5 do
                if not isAlarmRinging then break end
                tg.startTone(ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD, 600)
                Thread.sleep(800)
            end
            tg.release()
        end)
        isAlarmRinging = false
    end }).start()
end

local function playAudioAdhanOnly(loopAudio)
    acquireWakeLockMs(240000)
    local entry = getSelectedAdhanEntry()
    local localPath = resolveLocalAdhanFile(entry)
    if localPath then
        local ok = pcall(function()
            pcall(function() if service.stopSpeak then service.stopSpeak() end end)
            isAlarmRinging = true
            mediaPlayer = MediaPlayer()
            mediaPlayer.setAudioStreamType(AudioManager.STREAM_ALARM)
            mediaPlayer.setVolume(1.0, 1.0)
            mediaPlayer.setLooping(loopAudio)
            mediaPlayer.setDataSource(localPath)
            mediaPlayer.prepare()
            mediaPlayer.setOnCompletionListener(MediaPlayer.OnCompletionListener{ onCompletion = function() if not loopAudio then stopAllAlerts() end end })
            mediaPlayer.start()
            startVolumeKeyWatcher()
        end)
        if ok then return end
    end
    Thread(Runnable{ run = function() downloadEntrySilently(entry) end }).start()
    local urls = entry.urls or {}
    local function tryUrl(idx)
        if idx > #urls then playAlarmBellFallback(); return end
        local ok = pcall(function()
            pcall(function() if service.stopSpeak then service.stopSpeak() end end)
            isAlarmRinging = true
            mediaPlayer = MediaPlayer()
            mediaPlayer.setAudioStreamType(AudioManager.STREAM_ALARM)
            mediaPlayer.setVolume(1.0, 1.0)
            mediaPlayer.setLooping(loopAudio)
            mediaPlayer.setDataSource(urls[idx])
            mediaPlayer.setOnPreparedListener(MediaPlayer.OnPreparedListener{ onPrepared = function(mp) mp.start(); startVolumeKeyWatcher() end })
            mediaPlayer.setOnCompletionListener(MediaPlayer.OnCompletionListener{ onCompletion = function() if not loopAudio then stopAllAlerts() end end })
            mediaPlayer.setOnErrorListener(MediaPlayer.OnErrorListener{ onError = function(mp) pcall(function() mp.release() end); mediaPlayer = nil; tryUrl(idx + 1); return true end })
            mediaPlayer.prepareAsync()
        end)
        if not ok then tryUrl(idx + 1) end
    end
    tryUrl(1)
end

local function triggerSelectedAdhan()
    stopAllAlerts()
    boostVolumeToMax()
    playAudioAdhanOnly(false)
end

local function triggerIslamicAlarmWithAdhan()
    stopAllAlerts()
    boostVolumeToMax()
    playAudioAdhanOnly(true)
end

local function formatTime(dh)
    local h = floor(dh)
    local m = floor((dh - h) * 60 + 0.5)
    if m == 60 then m = 0; h = (h + 1) % 24 end
    local h12 = h % 12; if h12 == 0 then h12 = 12 end
    local time24 = string.format("%02d:%02d", h, m)
    if isRoman() then
        local periodRoman = "Subah"
        if h >= 12 and h < 16 then
            periodRoman = "Dopahar"
        elseif h >= 16 and h < 19 then
            periodRoman = "Shaam"
        elseif h >= 19 or h < 4 then
            periodRoman = "Raat"
        end
        if m == 0 then
            return string.format("%s ke %d baje", periodRoman, h12), time24
        else
            return string.format("%s ke %d baj kar %d minute", periodRoman, h12, m), time24
        end
    else
        local periodUrdu = "صبح"
        if h >= 12 and h < 16 then
            periodUrdu = "دوپہر"
        elseif h >= 16 and h < 19 then
            periodUrdu = "شام"
        elseif h >= 19 or h < 4 then
            periodUrdu = "رات"
        end
        if m == 0 then
            return string.format("%s کے %d بجے", periodUrdu, h12), time24
        else
            return string.format("%s کے %d بج کر %d منٹ", periodUrdu, h12, m), time24
        end
    end
end

local function getMaslakDisplayName(mKey)
    local useRoman = isRoman()
    local base = (mKey == "Hanafi" and (useRoman and "Hanafi" or "حنفی"))
        or (mKey == "Shafi" and (useRoman and "Shafi" or "شافعی"))
        or (mKey == "Maliki" and (useRoman and "Maliki" or "مالکی"))
        or (useRoman and "Hanbali" or "حنبلی")
    local subs = MASLAK_SUB_OPTIONS[mKey]
    if subs then
        local sk = getSetting("sub_maslak_" .. mKey, subs[1].key)
        for _, it in ipairs(subs) do
            if it.key == sk then
                return base .. " - " .. (useRoman and it.r or it.u)
            end
        end
    end
    return base
end

local function getDisplayCityName()
    return getDisplayCityNameFromRaw(getSetting("city_name", "Karachi"))
end

local function getJamaatDelayMinutesByLocation(pKey)
    local rawCity = string.lower(tostring(getSetting("city_name", "Karachi")))
    local isHaramain = string.find(rawCity, "makkah") or string.find(rawCity, "mecca") or string.find(rawCity, "madinah") or string.find(rawCity, "madina")
    if isHaramain then
        local haramDelays = {Fajr=25, Dhuhr=20, Asr=25, Maghrib=10, Isha=20}
        return haramDelays[pKey] or 15
    end
    local localDelays = {Fajr=20, Dhuhr=15, Asr=15, Maghrib=5, Isha=15}
    return localDelays[pKey] or 15
end

local function clearPendingJamaatState()
    saveSetting("pending_jamaat_active", "0")
    saveSetting("pending_jamaat_next_ms", "0")
    saveSetting("pending_jamaat_end_ms", "0")
    saveSetting("pending_jamaat_u", "")
    saveSetting("pending_jamaat_r", "")
    saveSetting("pending_jamaat_iv", "5")
end

local function speakJamaatAnnouncement(uP, rP, remMin)
    local jName = sanitizeStoredName(getSetting("jamaat_user_name", ""))
    acquireWakeLockMs(35000)
    boostVolumeToMax()
    pcall(function()
        local am = service.getSystemService(Context.AUDIO_SERVICE)
        if am then
            am.requestAudioFocus(nil, AudioManager.STREAM_ALARM, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
        end
    end)
    local msg = ""
    if remMin <= 0 then
        msg = L(jName .. " صاحب، نمازِ " .. uP .. " کی جماعت کھڑی ہونے کا وقت ہو گیا ہے۔",
                jName .. " sahab, namaz-e-" .. rP .. " ki jamaat khari hone ka waqt ho gaya hai.")
    else
        msg = L(jName .. " صاحب، نمازِ " .. uP .. " کی جماعت کھڑی ہونے میں " .. remMin .. " منٹ باقی ہیں۔",
                jName .. " sahab, namaz-e-" .. rP .. " ki jamaat khari hone mein " .. remMin .. " minute baqi hain.")
    end
    speak(msg, true)
    handler.postDelayed(Runnable{ run = function()
        boostVolumeToMax()
    end }, 150)
end

function triggerPrayerNotification(pKey, uName, rName)
    acquireWakeLockMs(40000)
    boostVolumeToMax()
    local alertType = getSetting("alert_type", "adhan")
    local userName = sanitizeStoredName(getSetting("user_name", ""))

    if alertType == "adhan" then
        triggerSelectedAdhan()
    elseif alertType == "name_tts" then
        speak(L(userName .. " صاحب، وقتِ " .. uName .. " ہو چکا ہے، نماز کی تیاری کر لیں۔", userName .. " sahab, " .. rName .. " ka waqt ho chuka hai, namaz ki tayyari kar lein."), true)
    elseif alertType == "alarm" then
        triggerIslamicAlarmWithAdhan()
    end

    local farz = {Fajr=true, Dhuhr=true, Asr=true, Maghrib=true, Isha=true}
    if isJamaatOn() and farz[pKey] then
        local iv = tonumber(getSetting("jamaat_interval_min", "5")) or 5
        local totalDelayMin = getJamaatDelayMinutesByLocation(pKey)
        local nowMs = System.currentTimeMillis()
        local jamaatEndMs = nowMs + (totalDelayMin * 60 * 1000)
        local firstNextMs = nowMs + (iv * 60 * 1000)
        saveSetting("pending_jamaat_active", "1")
        saveSetting("pending_jamaat_end_ms", tostring(jamaatEndMs))
        saveSetting("pending_jamaat_next_ms", tostring(firstNextMs))
        saveSetting("pending_jamaat_u", uName)
        saveSetting("pending_jamaat_r", rName)
        saveSetting("pending_jamaat_iv", tostring(iv))
    end
end

local lastTriggeredKey, timerRun = "", nil
local function checkAndTriggerBackgroundAlarms()
    pcall(function()
        acquireWakeLockMs(5000)
        local nowMs = System.currentTimeMillis()

        if isJamaatOn() and getSetting("pending_jamaat_active", "0") == "1" then
            local endMs = tonumber(getSetting("pending_jamaat_end_ms", "0")) or 0
            local nextMs = tonumber(getSetting("pending_jamaat_next_ms", "0")) or 0
            local iv = tonumber(getSetting("pending_jamaat_iv", "5")) or 5
            local uP = getSetting("pending_jamaat_u", "")
            local rP = getSetting("pending_jamaat_r", "")
            if endMs > 0 and nextMs > 0 and uP ~= "" then
                if nowMs >= nextMs then
                    local remMin = math.max(0, math.floor(((endMs - nowMs) / 60000.0) + 0.5))
                    speakJamaatAnnouncement(uP, rP, remMin)
                    local followingMs = nextMs + (iv * 60 * 1000)
                    if followingMs <= endMs + 30000 then
                        saveSetting("pending_jamaat_next_ms", tostring(followingMs))
                    else
                        clearPendingJamaatState()
                    end
                end
            else
                clearPendingJamaatState()
            end
        elseif not isJamaatOn() and getSetting("pending_jamaat_active", "0") == "1" then
            clearPendingJamaatState()
        end

        local cal = Calendar.getInstance()
        local dayKey = cal.get(Calendar.YEAR) .. "-" .. (cal.get(Calendar.MONTH) + 1) .. "-" .. cal.get(Calendar.DAY_OF_MONTH)
        local cur = string.format("%02d:%02d", cal.get(Calendar.HOUR_OF_DAY), cal.get(Calendar.MINUTE))
        local t = calculatePrayerTimes()
        local nawafil = getSetting("chk_farz_and_nawafil", false)
        local map = {}
        if getSetting("chk_farz_only", true) or nawafil then
            map = {{k="Fajr",u="فجر",r="Fajr"},{k="Dhuhr",u="ظہر",r="Dhuhr"},{k="Asr",u="عصر",r="Asr"},{k="Maghrib",u="مغرب",r="Maghrib"},{k="Isha",u="عشاء",r="Isha"}}
        end
        if nawafil then
            table.insert(map, {k="Ishraq",u="اشراق",r="Ishraq"})
            table.insert(map, {k="Chasht",u="چاشت",r="Chasht"})
            table.insert(map, {k="Tahajjud",u="تہجد",r="Tahajjud"})
        end
        local savedLastKey = getSetting("last_triggered_prayer_key", "")
        for _, p in ipairs(map) do
            local _, t24 = formatTime(t[p.k])
            local trigId = dayKey .. "_" .. p.k .. "_" .. t24
            if t24 == cur and lastTriggeredKey ~= trigId and savedLastKey ~= trigId then
                lastTriggeredKey = trigId
                saveSetting("last_triggered_prayer_key", trigId)
                triggerPrayerNotification(p.k, p.u, p.r)
                break
            end
        end
    end)
end

local function scheduleNextBackgroundCheckAlarm()
    pcall(function()
        local am = service.getSystemService(Context.ALARM_SERVICE)
        if am then
            local intent = Intent("com.jieshuo.prayer.MUSLIMZ_TICK_ALARM")
            intent.setPackage(service.getPackageName())
            local flags = (Build.VERSION.SDK_INT >= 23) and (PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE) or PendingIntent.FLAG_UPDATE_CURRENT
            local pi = PendingIntent.getBroadcast(service, 98765, intent, flags)
            local triggerAt = SystemClock.elapsedRealtime() + 20000
            if Build.VERSION.SDK_INT >= 23 then
                am.setExactAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, triggerAt, pi)
            else
                am.setExact(AlarmManager.ELAPSED_REALTIME_WAKEUP, triggerAt, pi)
            end
        end
    end)
end

local function ensureBackgroundEngineRunning()
    pcall(function()
        if not _G.PrayerMuslimzReceiver then
            local filter = IntentFilter()
            filter.addAction(Intent.ACTION_TIME_TICK)
            filter.addAction(Intent.ACTION_TIME_CHANGED)
            filter.addAction(Intent.ACTION_TIMEZONE_CHANGED)
            filter.addAction(Intent.ACTION_DATE_CHANGED)
            filter.addAction(Intent.ACTION_BOOT_COMPLETED)
            filter.addAction(Intent.ACTION_LOCKED_BOOT_COMPLETED)
            filter.addAction(Intent.ACTION_MY_PACKAGE_REPLACED)
            filter.addAction(Intent.ACTION_SCREEN_OFF)
            filter.addAction(Intent.ACTION_SCREEN_ON)
            filter.addAction(Intent.ACTION_USER_PRESENT)
            filter.addAction("com.jieshuo.prayer.MUSLIMZ_TICK_ALARM")
            local receiver = BroadcastReceiver{
                onReceive = function(ctx, intent)
                    checkAndTriggerBackgroundAlarms()
                    scheduleNextBackgroundCheckAlarm()
                end
            }
            _G.PrayerMuslimzReceiver = receiver
            if Build.VERSION.SDK_INT >= 33 then
                service.registerReceiver(receiver, filter, Context.RECEIVER_EXPORTED)
            else
                service.registerReceiver(receiver, filter)
            end
        end
    end)
    if not timerRun then
        timerRun = Runnable{ run = function()
            checkAndTriggerBackgroundAlarms()
            scheduleNextBackgroundCheckAlarm()
            handler.postDelayed(timerRun, 6000)
        end }
    end
    _G.PrayerMuslimzTimer = timerRun
    handler.removeCallbacks(timerRun)
    handler.postDelayed(timerRun, 1000)
    scheduleNextBackgroundCheckAlarm()
end

ensureBackgroundEngineRunning()

local function announceSingleTime(k, uL, rL)
    local t = calculatePrayerTimes()
    local c = getDisplayCityName()

    if k == "Sunrise" or k == "Sunset" then
        local f = formatTime(t[k])
        if not isRoman() then
            speak("شہر " .. c .. " میں آج " .. uL .. " کا وقت " .. f .. " پر ہے۔", true)
        else
            speak("Shehar " .. c .. " mein aaj " .. rL .. " ka waqt " .. f .. " par hai.", true)
        end
        return
    end

    if k == "Sahri" then
        local fStart = formatTime(t.SahriStart)
        local fEnd = formatTime(t.SahriEnd)
        if not isRoman() then
            speak("شہر " .. c .. " میں آج سحری کا وقت " .. fStart .. " سے شروع ہو کر " .. fEnd .. " تک ہے۔", true)
        else
            speak("Shehar " .. c .. " mein aaj Sahri ka waqt " .. fStart .. " se shuru ho kar " .. fEnd .. " tak hai.", true)
        end
        return
    end

    if k == "Iftar" then
        local fStart = formatTime(t.IftarStart)
        local fEnd = formatTime(t.IftarEnd)
        if not isRoman() then
            speak("شہر " .. c .. " میں آج افطاری کا وقت " .. fStart .. " سے شروع ہو کر " .. fEnd .. " تک ہے۔", true)
        else
            speak("Shehar " .. c .. " mein aaj Iftari ka waqt " .. fStart .. " se shuru ho kar " .. fEnd .. " tak hai.", true)
        end
        return
    end

    local endKeyMap = {
        Fajr = "FajrEnd",
        Ishraq = "IshraqEnd",
        Chasht = "ChashtEnd",
        Dhuhr = "DhuhrEnd",
        Asr = "AsrEnd",
        Maghrib = "MaghribEnd",
        Isha = "IshaEnd",
        Tahajjud = "TahajjudEnd"
    }
    local endK = endKeyMap[k]
    local m = getMaslakDisplayName(getSetting("maslak", "Hanafi"))
    local fStart = formatTime(t[k])
    if endK and t[endK] then
        local fEnd = formatTime(t[endK])
        if not isRoman() then
            speak("شہر " .. c .. "، مسلک " .. m .. " کے مطابق آج " .. uL .. " کا وقت " .. fStart .. " سے لے کر " .. fEnd .. " تک ہے۔", true)
        else
            speak("Shehar " .. c .. ", maslak " .. m .. " ke mutabiq aaj " .. rL .. " ka waqt " .. fStart .. " se le kar " .. fEnd .. " tak hai.", true)
        end
    else
        if not isRoman() then
            speak("شہر " .. c .. "، مسلک " .. m .. " کے مطابق آج " .. uL .. " کا وقت " .. fStart .. " پر ہے۔", true)
        else
            speak("Shehar " .. c .. ", maslak " .. m .. " ke mutabiq aaj " .. rL .. " ka waqt " .. fStart .. " par hai.", true)
        end
    end
end

local function applyOverlayWindowType(dlg)
    pcall(function()
        local w = dlg.getWindow()
        if w then w.setType((Build.VERSION.SDK_INT >= 26) and 2032 or 2003) end
    end)
    attachVolumeKeyListener(dlg)
end

local refreshSettingsUI, refreshMainMenuUI

local function showAlertTypeCheckboxDialog()
    local keys = {"adhan", "name_tts", "alarm"}
    local labels = {L("صرف منتخب شدہ اذان","Sirf Muntakhab Shuda Adhan"), L("نام کے ساتھ پکار","Naam ke Saath Pukar"), L("اسلامی الارم مع اذان","Islami Alarm ma Adhan")}
    local cur, idx = getSetting("alert_type", "adhan"), 0
    for i, k in ipairs(keys) do if k == cur then idx = i - 1; break end end
    local b = AlertDialog.Builder(service)
    b.setTitle(L("نوٹیفکیشن قسم پر چیک لگائیں", "Notification Qism par Check Lagayein"))
    b.setSingleChoiceItems(String(labels), idx, DialogInterface.OnClickListener{ onClick = function(d, w)
        saveSetting("alert_type", keys[w + 1])
        speak(L("محفوظ کر دیا گیا", "Mehfooz kar diya gaya"), true)
        if refreshSettingsUI then refreshSettingsUI() end
    end })
    b.setNeutralButton(L("ٹیسٹ اذان","Test Adhan"), DialogInterface.OnClickListener{ onClick = function() triggerSelectedAdhan() end })
    b.setPositiveButton(L("محفوظ","Mehfooz"), DialogInterface.OnClickListener{ onClick = function() speak(L("محفوظ کر دیا گیا", "Mehfooz kar diya gaya"), true); if refreshSettingsUI then refreshSettingsUI() end end })
    b.setNegativeButton(L("منسوخ","Mansookh"), DialogInterface.OnClickListener{ onClick = function() speak(L("منسوخ کر دیا گیا", "Mansookh kar diya gaya"), true) end })
    local dlg = b.create(); applyOverlayWindowType(dlg); dlg.show()
end

local function showReciterAdhanSelectorForMaslak(mKey)
    local list = ADHAN_CATALOG[mKey] or ADHAN_CATALOG["Hanafi"]
    local labels = {}
    for _, it in ipairs(list) do table.insert(labels, L(it.u, it.r)) end
    local idx = math.max(0, math.min(#list - 1, (tonumber(getSetting("selected_adhan_idx_" .. mKey, "1")) or 1) - 1))
    local b = AlertDialog.Builder(service)
    b.setTitle(L("اس مسلک کی اذان منتخب کریں", "Is Maslak ki Adhan Muntakhab Karein"))
    b.setSingleChoiceItems(String(labels), idx, DialogInterface.OnClickListener{ onClick = function(d, w)
        saveSetting("selected_adhan_idx_" .. mKey, tostring(w + 1))
        Thread(Runnable{ run = function() downloadEntrySilently(list[w + 1]) end }).start()
        speak(L("محفوظ کر دیا گیا", "Mehfooz kar diya gaya"), true)
        if refreshSettingsUI then refreshSettingsUI() end
    end })
    b.setNeutralButton(L("ٹیسٹ اذان","Test Adhan"), DialogInterface.OnClickListener{ onClick = function() triggerSelectedAdhan() end })
    b.setPositiveButton(L("محفوظ","Mehfooz"), DialogInterface.OnClickListener{ onClick = function() speak(L("محفوظ کر دیا گیا","Mehfooz kar diya gaya"), true); if refreshSettingsUI then refreshSettingsUI() end end })
    b.setNegativeButton(L("منسوخ","Mansookh"), DialogInterface.OnClickListener{ onClick = function() speak(L("منسوخ کر دیا گیا", "Mansookh kar diya gaya"), true) end })
    local dlg = b.create(); applyOverlayWindowType(dlg); dlg.show()
end

local function showMaslakCheckboxDialog()
    local sv = ScrollView(service)
    local cont = LinearLayout(service); cont.setOrientation(LinearLayout.VERTICAL); cont.setPadding(36, 24, 36, 24); sv.addView(cont)
    local mKeys = {"Hanafi", "Shafi", "Maliki", "Hanbali"}
    local mLabs = {L("حنفی","Hanafi"), L("شافعی","Shafi"), L("مالکی","Maliki"), L("حنبلی","Hanbali")}
    local curM = getSetting("maslak", "Hanafi")
    local mCbs, subConts, subCbs = {}, {}, {}

    for i, mk in ipairs(mKeys) do
        local cb = CheckBox(service); cb.setText(mLabs[i]); cb.setChecked(curM == mk); mCbs[i] = cb; cont.addView(cb)
        local sb = LinearLayout(service); sb.setOrientation(LinearLayout.VERTICAL); sb.setPadding(48, 6, 12, 14)
        sb.setVisibility((curM == mk) and View.VISIBLE or View.GONE)
        subConts[mk] = sb; subCbs[mk] = {}; cont.addView(sb)

        local opts = MASLAK_SUB_OPTIONS[mk] or {}
        local sSub = getSetting("sub_maslak_" .. mk, opts[1] and opts[1].key or "")
        for si, so in ipairs(opts) do
            local scb = CheckBox(service); scb.setText(L(so.u, so.r)); scb.setChecked(curM == mk and sSub == so.key)
            subCbs[mk][si] = scb; sb.addView(scb)
            scb.setOnClickListener(View.OnClickListener{ onClick = function()
                for k = 1, #subCbs[mk] do subCbs[mk][k].setChecked(k == si) end
                saveSetting("maslak", mk); saveSetting("sub_maslak_" .. mk, so.key)
                if so.key == "hanafi_dawat_islami" then
                    local curA = tonumber(getSetting("selected_adhan_idx_Hanafi", "1")) or 1
                    if curA ~= 1 and curA ~= 2 then
                        saveSetting("selected_adhan_idx_Hanafi", "1")
                    end
                end
                speak(L("محفوظ کر دیا گیا", "Mehfooz kar diya gaya"), true)
                if refreshSettingsUI then refreshSettingsUI() end
            end })
        end

        cb.setOnClickListener(View.OnClickListener{ onClick = function()
            for j = 1, #mCbs do
                mCbs[j].setChecked(j == i)
                subConts[mKeys[j]].setVisibility((j == i) and View.VISIBLE or View.GONE)
            end
            saveSetting("maslak", mk)
            local actS = getSetting("sub_maslak_" .. mk, opts[1] and opts[1].key or "")
            for si, so in ipairs(opts) do subCbs[mk][si].setChecked(so.key == actS) end
            speak(L("محفوظ کر دیا گیا", "Mehfooz kar diya gaya"), true)
            if refreshSettingsUI then refreshSettingsUI() end
        end })
    end

    local b = AlertDialog.Builder(service)
    b.setTitle(L("مسلک کا انتخاب کریں", "Maslak ka Intikhab Karein")); b.setView(sv)
    b.setNeutralButton(L("ٹیسٹ اذان","Test Adhan"), DialogInterface.OnClickListener{ onClick = function() triggerSelectedAdhan() end })
    b.setPositiveButton(L("محفوظ","Mehfooz"), DialogInterface.OnClickListener{ onClick = function(d)
        editor.commit(); speak(L("محفوظ کر دیا گیا","Mehfooz kar diya gaya"), true); if refreshSettingsUI then refreshSettingsUI() end; d.dismiss()
        showReciterAdhanSelectorForMaslak(getSetting("maslak", "Hanafi"))
    end })
    b.setNegativeButton(L("منسوخ","Mansookh"), DialogInterface.OnClickListener{ onClick = function() speak(L("منسوخ کر دیا گیا", "Mansookh kar diya gaya"), true) end })
    local dlg = b.create(); applyOverlayWindowType(dlg); dlg.show()
end

local function showJamaatAlertSettingsDialog()
    local sv = ScrollView(service)
    local cont = LinearLayout(service); cont.setOrientation(LinearLayout.VERTICAL); cont.setPadding(36, 24, 36, 24); sv.addView(cont)
    local isEn = isJamaatOn()
    local curIv = tonumber(getSetting("jamaat_interval_min", "5")) or 5
    local curN = sanitizeStoredName(getSetting("jamaat_user_name", ""))

    local cbOn = CheckBox(service); cbOn.setText(L("جماعت الرٹ آن", "Jamaat Alert On")); cbOn.setChecked(isEn); cont.addView(cbOn)
    local cbOff = CheckBox(service); cbOff.setText(L("جماعت الرٹ آف", "Jamaat Alert Off")); cbOff.setChecked(not isEn); cont.addView(cbOff)

    local btnRow = LinearLayout(service); btnRow.setOrientation(LinearLayout.HORIZONTAL); btnRow.setPadding(0, 8, 0, 8); cont.addView(btnRow)
    local btnOn = Button(service); btnOn.setText(L("آن کریں", "On Karein")); btnRow.addView(btnOn)
    local btnOff = Button(service); btnOff.setText(L("آف کریں", "Off Karein")); btnRow.addView(btnOff)

    local t1 = TextView(service); t1.setText(L("وقفہ منتخب کریں:", "Waqfa muntakhab karein:")); t1.setPadding(0, 16, 0, 8); cont.addView(t1)
    local cb3 = CheckBox(service); cb3.setText(L("3 منٹ کا وقفہ", "3 Minute ka Waqfa")); cb3.setChecked(curIv == 3); cont.addView(cb3)
    local cb5 = CheckBox(service); cb5.setText(L("5 منٹ کا وقفہ", "5 Minute ka Waqfa")); cb5.setChecked(curIv == 5); cont.addView(cb5)

    local t2 = TextView(service); t2.setText(L("جماعت الرٹ کے لیے اپنا نام لکھیں یا وائس ان پٹ سے درج کریں:", "Jamaat Alert ke liye apna naam likhein ya Voice Input se darj karein:")); t2.setPadding(0, 16, 0, 8); cont.addView(t2)
    local inp = EditText(service); inp.setText(curN); cont.addView(inp)
    local vBtn = Button(service); vBtn.setText(L("وائس ان پٹ", "Voice Input")); cont.addView(vBtn)

    local function applyJamaatToggle(stateOn)
        cbOn.setChecked(stateOn)
        cbOff.setChecked(not stateOn)
        setJamaatOn(stateOn)
        if not stateOn then
            clearPendingJamaatState()
        end
        speak(stateOn and L("جماعت الرٹ آن، محفوظ کر دیا گیا", "Jamaat Alert On, mehfooz kar diya gaya") or L("جماعت الرٹ آف، محفوظ کر دیا گیا", "Jamaat Alert Off, mehfooz kar diya gaya"), true)
        if refreshSettingsUI then refreshSettingsUI() end
    end

    cbOn.setOnClickListener(View.OnClickListener{ onClick = function() applyJamaatToggle(true) end })
    btnOn.setOnClickListener(View.OnClickListener{ onClick = function() applyJamaatToggle(true) end })
    cbOff.setOnClickListener(View.OnClickListener{ onClick = function() applyJamaatToggle(false) end })
    btnOff.setOnClickListener(View.OnClickListener{ onClick = function() applyJamaatToggle(false) end })

    cb3.setOnClickListener(View.OnClickListener{ onClick = function() cb3.setChecked(true); cb5.setChecked(false); saveSetting("jamaat_interval_min", "3"); saveSetting("pending_jamaat_iv", "3"); speak(L("محفوظ کر دیا گیا","Mehfooz kar diya gaya"), true); if refreshSettingsUI then refreshSettingsUI() end end })
    cb5.setOnClickListener(View.OnClickListener{ onClick = function() cb5.setChecked(true); cb3.setChecked(false); saveSetting("jamaat_interval_min", "5"); saveSetting("pending_jamaat_iv", "5"); speak(L("محفوظ کر دیا گیا","Mehfooz kar diya gaya"), true); if refreshSettingsUI then refreshSettingsUI() end end })
    vBtn.setOnClickListener(View.OnClickListener{ onClick = function()
        startVoiceRecognition("", function(sp)
            if sp and sp ~= "" then inp.setText(sp); saveSetting("jamaat_user_name", sp); speak(L("محفوظ کر دیا گیا","Mehfooz kar diya gaya"), true); if refreshSettingsUI then refreshSettingsUI() end end
        end, false)
    end })

    local b = AlertDialog.Builder(service)
    b.setTitle(L("جماعت الرٹ سیٹنگز", "Jamaat Alert Settings")); b.setView(sv)
    b.setNeutralButton(L("ٹیسٹ جماعت الرٹ","Test Jamaat Alert"), DialogInterface.OnClickListener{ onClick = function()
        local tx = tostring(inp.getText()):gsub("^%s+",""):gsub("%s+$","")
        if tx ~= "" then saveSetting("jamaat_user_name", tx) end
        speakJamaatAnnouncement("فجر", "Fajr", tonumber(getSetting("jamaat_interval_min", "5")) or 5)
    end })
    b.setPositiveButton(L("محفوظ","Mehfooz"), DialogInterface.OnClickListener{ onClick = function()
        local tx = tostring(inp.getText()):gsub("^%s+",""):gsub("%s+$","")
        if tx ~= "" then saveSetting("jamaat_user_name", tx) end
        editor.commit(); speak(L("محفوظ کر دیا گیا","Mehfooz kar diya gaya"), true); if refreshSettingsUI then refreshSettingsUI() end
    end })
    b.setNegativeButton(L("منسوخ","Mansookh"), DialogInterface.OnClickListener{ onClick = function() speak(L("منسوخ کر دیا گیا", "Mansookh kar diya gaya"), true) end })
    local dlg = b.create(); applyOverlayWindowType(dlg); dlg.show()
end

local function showPrayerCheckboxesDialog()
    local sv = ScrollView(service)
    local cont = LinearLayout(service); cont.setOrientation(LinearLayout.VERTICAL); cont.setPadding(36, 24, 36, 24); sv.addView(cont)
    local isFN = getSetting("chk_farz_and_nawafil", false)
    local cb1 = CheckBox(service); cb1.setText(L("صرف فرض نمازیں","Sirf Farz Namazein")); cb1.setChecked(not isFN); cont.addView(cb1)
    local cb2 = CheckBox(service); cb2.setText(L("فرض نماز اور نوافل","Farz Namaz aur Nawafil")); cb2.setChecked(isFN); cont.addView(cb2)
    cb1.setOnClickListener(View.OnClickListener{ onClick = function() cb1.setChecked(true); cb2.setChecked(false); saveSetting("chk_farz_only", true); saveSetting("chk_farz_and_nawafil", false); speak(L("محفوظ کر دیا گیا","Mehfooz kar diya gaya"), true); if refreshSettingsUI then refreshSettingsUI() end end })
    cb2.setOnClickListener(View.OnClickListener{ onClick = function() cb2.setChecked(true); cb1.setChecked(false); saveSetting("chk_farz_only", false); saveSetting("chk_farz_and_nawafil", true); speak(L("محفوظ کر دیا گیا","Mehfooz kar diya gaya"), true); if refreshSettingsUI then refreshSettingsUI() end end })
    local b = AlertDialog.Builder(service); b.setTitle(L("نمازوں کے چیک باکس","Namazon ke Checkbox")); b.setView(sv)
    b.setPositiveButton(L("محفوظ","Mehfooz"), DialogInterface.OnClickListener{ onClick = function() editor.commit(); speak(L("محفوظ کر دیا گیا","Mehfooz kar diya gaya"), true); if refreshSettingsUI then refreshSettingsUI() end end })
    b.setNegativeButton(L("منسوخ","Mansookh"), DialogInterface.OnClickListener{ onClick = function() speak(L("منسوخ کر دیا گیا", "Mansookh kar diya gaya"), true) end })
    local dlg = b.create(); applyOverlayWindowType(dlg); dlg.show()
end

local function showPakistanProvincesDialog()
    local pLabs = {}
    for _, p in ipairs(PAKISTAN_PROVINCES) do table.insert(pLabs, L(p.u, p.r)) end
    local b = AlertDialog.Builder(service)
    b.setTitle(L("پاکستان کا صوبہ منتخب کریں", "Pakistan ka Suba Muntakhab Karein"))
    b.setItems(String(pLabs), DialogInterface.OnClickListener{ onClick = function(d, pi)
        local prov = PAKISTAN_PROVINCES[pi + 1]
        if prov then
            d.dismiss()
            local cLabs = {}
            for _, c in ipairs(prov.cities) do table.insert(cLabs, L(c.u, c.r)) end
            local cb = AlertDialog.Builder(service)
            cb.setTitle(L(prov.u .. " کے شہر منتخب کریں", prov.r .. " ke Shehar Muntakhab Karein"))
            cb.setItems(String(cLabs), DialogInterface.OnClickListener{ onClick = function(cd, ci)
                local ch = prov.cities[ci + 1]
                if ch then
                    saveSetting("city_name", ch.r); saveSetting("lat", ch.lat); saveSetting("lng", ch.lng)
                    speak(L("محفوظ کر دیا گیا", "Mehfooz kar diya gaya"), true)
                    if refreshSettingsUI then refreshSettingsUI() end
                end
            end })
            cb.setNegativeButton(L("منسوخ","Mansookh"), DialogInterface.OnClickListener{ onClick = function() speak(L("منسوخ کر دیا گیا", "Mansookh kar diya gaya"), true) end })
            local cdlg = cb.create(); applyOverlayWindowType(cdlg); cdlg.show()
        end
    end })
    b.setNegativeButton(L("منسوخ","Mansookh"), DialogInterface.OnClickListener{ onClick = function() speak(L("منسوخ کر دیا گیا", "Mansookh kar diya gaya"), true) end })
    local dlg = b.create(); applyOverlayWindowType(dlg); dlg.show()
end

local function showCitySelectorDialog()
    if getSetting("app_mode", "online") ~= "online" then showPakistanProvincesDialog(); return end
    local items = {L("خودکار لوکیشن حاصل کریں","Khudkar Location Hasil Karein"), L("پاکستان (صوبہ اور شہر منتخب کریں)","Pakistan (Suba aur Shehar Muntakhab Karein)"), L("مکہ مکرمہ","Makkah Mukarramah"), L("مدینہ منورہ","Madinah Munawwarah")}
    local b = AlertDialog.Builder(service); b.setTitle(L("لوکیشن یا شہر منتخب کریں","Location ya Shehar Muntakhab Karein"))
    b.setItems(String(items), DialogInterface.OnClickListener{ onClick = function(d, idx)
        if idx == 0 then autoDetectLocation(false, function() if refreshSettingsUI then refreshSettingsUI() end end)
        elseif idx == 1 then d.dismiss(); showPakistanProvincesDialog()
        elseif idx == 2 then saveSetting("city_name","Makkah"); saveSetting("lat","21.3891"); saveSetting("lng","39.8579"); speak(L("محفوظ کر دیا گیا","Mehfooz kar diya gaya"), true); if refreshSettingsUI then refreshSettingsUI() end
        elseif idx == 3 then saveSetting("city_name","Madinah"); saveSetting("lat","24.5247"); saveSetting("lng","39.5692"); speak(L("محفوظ کر دیا گیا","Mehfooz kar diya gaya"), true); if refreshSettingsUI then refreshSettingsUI() end end
    end })
    b.setNegativeButton(L("منسوخ","Mansookh"), DialogInterface.OnClickListener{ onClick = function() speak(L("منسوخ کر دیا گیا", "Mansookh kar diya gaya"), true) end })
    local dlg = b.create(); applyOverlayWindowType(dlg); dlg.show()
end

local function showNameInputDialog(cur)
    local b = AlertDialog.Builder(service); b.setTitle(L("اپنا نام لکھیں یا وائس ان پٹ سے درج کریں","Apna Naam Likhein ya Voice Input se Darj Karein"))
    local inp = EditText(service); inp.setText(sanitizeStoredName(cur)); b.setView(inp)
    b.setPositiveButton(L("محفوظ","Mehfooz"), DialogInterface.OnClickListener{ onClick = function()
        local tx = tostring(inp.getText()); if tx ~= "" then saveSetting("user_name", tx); speak(L("محفوظ کر دیا گیا","Mehfooz kar diya gaya"), true); if refreshSettingsUI then refreshSettingsUI() end end
    end })
    b.setNeutralButton(L("وائس ان پٹ","Voice Input"), DialogInterface.OnClickListener{ onClick = function()
        startVoiceRecognition("", function(sp)
            if sp and sp ~= "" then saveSetting("user_name", sp); speak(L("محفوظ کر دیا گیا","Mehfooz kar diya gaya"), true); if refreshSettingsUI then refreshSettingsUI() end end
        end, false)
    end })
    b.setNegativeButton(L("منسوخ","Mansookh"), DialogInterface.OnClickListener{ onClick = function() speak(L("منسوخ کر دیا گیا", "Mansookh kar diya gaya"), true) end })
    local dlg = b.create(); applyOverlayWindowType(dlg); dlg.show()
end

local function showSetApiKeyDialog()
    local b = AlertDialog.Builder(service); b.setTitle(L("اے پی آئی کلید پیسٹ کریں","API Key Paste Karein"))
    local inp = EditText(service); inp.setText(getSetting("gemini_api_key", "")); b.setView(inp)
    b.setPositiveButton(L("محفوظ","Mehfooz"), DialogInterface.OnClickListener{ onClick = function()
        local k = tostring(inp.getText()):gsub("%s+","")
        if k ~= "" then saveSetting("gemini_api_key", k); speak(L("محفوظ کر دیا گیا","Mehfooz kar diya gaya"), true); if refreshSettingsUI then refreshSettingsUI() end end
    end })
    b.setNegativeButton(L("منسوخ","Mansookh"), DialogInterface.OnClickListener{ onClick = function() speak(L("منسوخ کر دیا گیا", "Mansookh kar diya gaya"), true) end })
    local dlg = b.create(); applyOverlayWindowType(dlg); dlg.show()
end

local settingsActionMap = {}
local function buildSettingsItemsList()
    settingsActionMap = {}
    local list = {}
    local function add(id, lbl) table.insert(list, lbl); table.insert(settingsActionMap, id) end
    local isOn = (getSetting("app_mode", "online") == "online")
    local selAdhan = getSelectedAdhanEntry()
    local jEn = isJamaatOn()
    local jIv = tostring(tonumber(getSetting("jamaat_interval_min", "5")) or 5)
    local jSt = jEn and L("آن (" .. jIv .. " منٹ)", "On (" .. jIv .. " Minute)") or L("آف", "Off")
    local aType = getSetting("alert_type", "adhan")
    local aLbl = (aType == "adhan" and L("صرف منتخب شدہ اذان","Sirf Muntakhab Shuda Adhan")) or (aType == "name_tts" and L("نام کے ساتھ پکار","Naam ke Saath Pukar")) or L("اسلامی الارم مع اذان","Islami Alarm ma Adhan")
    local pSt = getSetting("chk_farz_and_nawafil", false) and L("فرض نماز اور نوافل","Farz Namaz aur Nawafil") or L("صرف فرض نمازیں","Sirf Farz Namazein")
    local currentLangDisplay = L("اردو", "Roman English")
    local dispUserName = sanitizeStoredName(getSetting("user_name", ""))

    add("maslak", L("مسلک، موجودہ: " .. getMaslakDisplayName(getSetting("maslak","Hanafi")), "Maslak, Maujooda: " .. getMaslakDisplayName(getSetting("maslak","Hanafi"))))
    add("reciter_adhan", L("مسلک کی اذان منتخب کریں، موجودہ: " .. L(selAdhan.u, selAdhan.r), "Maslak ki Adhan Muntakhab Karein, Maujooda: " .. L(selAdhan.u, selAdhan.r)))
    add("prayers", L("نمازوں کے چیک باکس، موجودہ: " .. pSt, "Namazon ke Checkbox, Maujooda: " .. pSt))
    add("alert_checkbox", L("نوٹیفکیشن قسم چیک باکس، موجودہ: " .. aLbl, "Notification Qism Checkbox, Maujooda: " .. aLbl))
    add("jamaat_alert", L("جماعت الرٹ، موجودہ: " .. jSt, "Jamaat Alert, Maujooda: " .. jSt))
    add("name", L("اپنا نام درج کریں، موجودہ: " .. dispUserName, "Apna Naam Darj Karein, Maujooda: " .. dispUserName))
    add("city", L("لوکیشن یا شہر منتخب کریں، موجودہ: " .. getDisplayCityName(), "Location ya Shehar Muntakhab Karein, Maujooda: " .. getDisplayCityName()))
    add("lang", L("زبان تبدیل کریں، موجودہ: " .. currentLangDisplay, "Zaban Tabdeel Karein, Maujooda: " .. currentLangDisplay))
    add("mode", L("موڈ تبدیل کریں، موجودہ: " .. (isOn and L("آن لائن موڈ","Online Mode") or L("آف لائن موڈ","Offline Mode")), "Mode Tabdeel Karein, Maujooda: " .. (isOn and L("آن لائن موڈ","Online Mode") or L("آف لائن موڈ","Offline Mode"))))
    if isOn then
        add("set_api", L("اے پی آئی کلید درج کریں", "API Key Darj Karein"))
        add("create_api", L("نئی اے پی آئی کلید بنائیں", "Nayi API Key Banayein"))
    end
    add("test_adhan", L("ٹیسٹ اذان", "Test Adhan"))
    add("test_alarm", L("ٹیسٹ اسلامی الارم مع اذان", "Test Islami Alarm ma Adhan"))
    add("stop_test", L("چلتی ہوئی اذان یا الارم بند کریں", "Chalti Hui Adhan ya Alarm Band Karein"))
    add("complete_save", L("محفوظ", "Mehfooz"))
    add("cancel_settings", L("منسوخ", "Mansookh"))
    add("close_settings", L("کلوز", "Close"))
    return list
end

local openSettingsMenu

refreshSettingsUI = function()
    pcall(function()
        if settingsDialog and settingsDialog.isShowing() then
            settingsDialog.dismiss()
            openSettingsMenu()
        end
    end)
    if refreshMainMenuUI then refreshMainMenuUI() end
end

openSettingsMenu = function()
    autoEnsureAllAdhans()
    local lv = ListView(service)
    local al = ArrayList()
    for _, it in ipairs(buildSettingsItemsList()) do al.add(it) end
    settingsAdapter = ArrayAdapter(service, android.R.layout.simple_list_item_1, al)
    lv.setAdapter(settingsAdapter)
    lv.setOnItemClickListener(AdapterView.OnItemClickListener{ onItemClick = function(p, v, idx)
        local act = settingsActionMap[idx + 1]
        if act == "maslak" then showMaslakCheckboxDialog()
        elseif act == "reciter_adhan" then showReciterAdhanSelectorForMaslak(getSetting("maslak", "Hanafi"))
        elseif act == "prayers" then showPrayerCheckboxesDialog()
        elseif act == "alert_checkbox" then showAlertTypeCheckboxDialog()
        elseif act == "jamaat_alert" then showJamaatAlertSettingsDialog()
        elseif act == "name" then showNameInputDialog(getSetting("user_name", ""))
        elseif act == "city" then showCitySelectorDialog()
        elseif act == "lang" then
            local nl = isRoman() and "urdu" or "roman"
            saveSetting("ui_lang", nl)
            refreshSettingsUI()
            speak(L("اردو زبان منتخب کر لی گئی ہے", "Roman English zaban muntakhab kar li gayi hai"), true)
        elseif act == "mode" then
            local m = (getSetting("app_mode", "online") == "offline") and "online" or "offline"
            saveSetting("app_mode", m); refreshSettingsUI()
            speak(L("محفوظ کر دیا گیا", "Mehfooz kar diya gaya"), true)
        elseif act == "set_api" then showSetApiKeyDialog()
        elseif act == "create_api" then
            pcall(function() local i = Intent(Intent.ACTION_VIEW, Uri.parse("https://aistudio.google.com/app/apikey")); i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK); service.startActivity(i) end)
        elseif act == "test_adhan" then triggerSelectedAdhan()
        elseif act == "test_alarm" then triggerIslamicAlarmWithAdhan()
        elseif act == "stop_test" then stopAllAlerts(); clearPendingJamaatState(); speak(L("اذان اور الارم بند کر دیے گئے ہیں۔","Adhan aur alarm band kar diye gaye hain."), true)
        elseif act == "complete_save" then
            editor.commit()
            ensureBackgroundEngineRunning()
            checkAndTriggerBackgroundAlarms()
            showSavedWithCloseDialog()
        elseif act == "cancel_settings" then
            speak(L("منسوخ کر دیا گیا", "Mansookh kar diya gaya"), true)
            closeDialogAndGoHome()
        elseif act == "close_settings" then
            speak(L("کلوز کر دیا گیا", "Close kar diya gaya"), true)
            closeDialogAndGoHome()
        end
    end })
    local b = AlertDialog.Builder(service); b.setTitle(L("سیٹنگز","Settings")); b.setView(lv); b.setCancelable(false)
    b.setPositiveButton(L("محفوظ","Mehfooz"), DialogInterface.OnClickListener{ onClick = function()
        editor.commit()
        ensureBackgroundEngineRunning()
        checkAndTriggerBackgroundAlarms()
        showSavedWithCloseDialog()
    end })
    b.setNeutralButton(L("منسوخ","Mansookh"), DialogInterface.OnClickListener{ onClick = function()
        speak(L("منسوخ کر دیا گیا", "Mansookh kar diya gaya"), true)
        closeDialogAndGoHome()
    end })
    b.setNegativeButton(L("کلوز","Close"), DialogInterface.OnClickListener{ onClick = function()
        speak(L("کلوز کر دیا گیا", "Close kar diya gaya"), true)
        closeDialogAndGoHome()
    end })
    settingsDialog = b.create(); applyOverlayWindowType(settingsDialog); settingsDialog.show()
end

local function normalizeSpeechText(str)
    local s = string.lower(tostring(str or ""))
    local diacritics = {"\217\139","\217\140","\217\141","\217\142","\217\143","\217\144","\217\145","\217\146","\217\176"}
    for _, d in ipairs(diacritics) do
        s = s:gsub(d, "")
    end
    s = s:gsub("\219\129", "\217\135")
    s = s:gsub("\219\128", "\217\135")
    s = s:gsub("\218\190", "\217\135")
    return s
end

local function hasAnyWord(text, list)
    for _, w in ipairs(list) do
        local nw = normalizeSpeechText(w)
        if string.find(text, nw, 1, true) then
            return true
        end
    end
    return false
end

local function handleVoiceCommand()
    startVoiceRecognition(
        "",
        function(cmd)
            if not cmd then return end
            local c = normalizeSpeechText(cmd)

            if hasAnyWord(c, {"sunrise", "tulu", "طلوع", "نکلنے", "तुलू"}) then
                announceSingleTime("Sunrise", "طلوعِ آفتاب", "Sunrise")
            elseif hasAnyWord(c, {"sunset", "ghuroob", "guroob", "غروب", "گروپ", "غروپ", "ڈوبنے", "गुरूब", "गरूब"}) then
                announceSingleTime("Sunset", "غروبِ آفتاب", "Sunset")
            elseif hasAnyWord(c, {"sahri", "sehri", "sari", "سحری", "سہری", "سحري", "सहरी", "सेहरी"}) then
                announceSingleTime("Sahri", "سحری", "Sahri")
            elseif hasAnyWord(c, {"iftar", "iftari", "aftar", "افطار", "افتار", "افطاري", "इफ्तार", "इफ्तारी"}) then
                announceSingleTime("Iftar", "افطاری", "Iftar")
            elseif hasAnyWord(c, {"fajr", "fajar", "fazr", "فجر", "فزر", "फजर", "फज्र"}) then
                announceSingleTime("Fajr", "نمازِ فجر", "Namaz-e-Fajr")
            elseif hasAnyWord(c, {"ishraq", "ishrak", "اشراق", "इशराक"}) then
                announceSingleTime("Ishraq", "اشراق", "Ishraq")
            elseif hasAnyWord(c, {"chasht", "duha", "چاشت", "चाश्त"}) then
                announceSingleTime("Chasht", "چاشت", "Chasht")
            elseif hasAnyWord(c, {"dhuhr", "zuhr", "zohar", "zuhar", "zohr", "ظہر", "زہر", "ظهر", "زهر", "ظہ", "ظه", "ज़ोहर", "जोहर", "ज़ुहर", "जुहर", "ज़ुह्र", "जहर", "ज़हर"}) then
                announceSingleTime("Dhuhr", "نمازِ ظہر", "Namaz-e-Dhuhr")
            elseif hasAnyWord(c, {"asr", "asar", "عصر", "اسر", "असर", "अस्र"}) then
                announceSingleTime("Asr", "نمازِ عصر", "Namaz-e-Asr")
            elseif hasAnyWord(c, {"maghrib", "magrib", "maghreb", "مغرب", "مغریب", "मगरिब", "मग़रिब"}) then
                announceSingleTime("Maghrib", "نمازِ مغرب", "Namaz-e-Maghrib")
            elseif hasAnyWord(c, {"isha", "esha", "عشاء", "عشا", "اشا", "عشائ", "ईशा", "इशा"}) then
                announceSingleTime("Isha", "نمازِ عشاء", "Namaz-e-Isha")
            elseif hasAnyWord(c, {"tahajjud", "tahajud", "تہجد", "تھجد", "तहज्जुद"}) then
                announceSingleTime("Tahajjud", "تہجد", "Tahajjud")
            elseif hasAnyWord(c, {"qibla", "kibla", "قبلہ", "क़िबला", "किबला"}) then
                announceQiblaDirection()
            elseif hasAnyWord(c, {"islamic", "hijri", "اسلامی", "ہجری", "इस्लामी", "हिजरी"}) then
                local di = getTodayIslamicAndEnglishDate()
                speak(L("آج " .. di.day .. " ہے اور اسلامی تاریخ " .. di.hijriDate .. " ہے۔", "Aaj " .. di.day .. " hai aur Islami tareekh " .. di.hijriDate .. " hai."), true)
            elseif hasAnyWord(c, {"date", "tareekh", "تاریخ", "तारीख"}) then
                local di = getTodayIslamicAndEnglishDate()
                speak(di.fullBanner, true)
            else
                local heardFirst = tostring(cmd):match("^([^|]+)") or tostring(cmd)
                if not isRoman() then
                    speak("آپ نے کہا: " .. heardFirst .. "۔ براہ کرم کسی نماز یا سحری و افطاری کا نام بولیں۔", true)
                else
                    speak("Aap ne kaha: " .. heardFirst .. ". Barah-e-karam kisi namaz ya sahri o iftari ka naam bolein.", true)
                end
            end
        end,
        true
    )
end

local function buildMainItemsList()
    return {
        L("وائس ان پٹ", "Voice Input"),
        L("قبلہ رخ معلوم کریں", "Qibla Rukh Maloom Karein"),
        L("سیٹنگز", "Settings"),
        L("منسوخ", "Mansookh"),
        L("کلوز", "Close")
    }
end

refreshMainMenuUI = function()
    pcall(function()
        local di = getTodayIslamicAndEnglishDate()
        if headerTextView then headerTextView.setText(di.fullBanner) end
        if mainDialog and mainDialog.isShowing() and mainAdapter then
            mainDialog.setTitle(L("اسلامی اوقاتِ نماز ایکسٹینشن", "Islami Auqat-e-Namaz Extension"))
            mainAdapter.clear()
            for _, it in ipairs(buildMainItemsList()) do mainAdapter.add(it) end
            mainAdapter.notifyDataSetChanged()
        end
    end)
end

local function openMainExtensionDialog(silentBanner)
    local di = getTodayIslamicAndEnglishDate()
    if mainDialog and mainDialog.isShowing() then
        refreshMainMenuUI()
        if not silentBanner then speak(di.fullBanner) end
        return
    end
    local root = LinearLayout(service); root.setOrientation(LinearLayout.VERTICAL)
    headerTextView = TextView(service); headerTextView.setText(di.fullBanner); headerTextView.setTextSize(16); headerTextView.setPadding(32, 24, 32, 24); headerTextView.setFocusable(true); root.addView(headerTextView)
    local lv = ListView(service); local al = ArrayList()
    for _, it in ipairs(buildMainItemsList()) do al.add(it) end
    mainAdapter = ArrayAdapter(service, android.R.layout.simple_list_item_1, al); lv.setAdapter(mainAdapter); root.addView(lv)
    lv.setOnItemClickListener(AdapterView.OnItemClickListener{ onItemClick = function(p, v, idx)
        if idx == 0 then handleVoiceCommand()
        elseif idx == 1 then announceQiblaDirection()
        elseif idx == 2 then openSettingsMenu()
        elseif idx == 3 then
            speak(L("منسوخ کر دیا گیا", "Mansookh kar diya gaya"), true)
            closeDialogAndGoHome()
        elseif idx == 4 then
            speak(L("کلوز کر دیا گیا", "Close kar diya gaya"), true)
            closeDialogAndGoHome()
        end
    end })
    local b = AlertDialog.Builder(service); b.setTitle(L("اسلامی اوقاتِ نماز ایکسٹینشن", "Islami Auqat-e-Namaz Extension")); b.setView(root); b.setCancelable(true)
    b.setNeutralButton(L("منسوخ", "Mansookh"), DialogInterface.OnClickListener{ onClick = function()
        speak(L("منسوخ کر دیا گیا", "Mansookh kar diya gaya"), true)
        closeDialogAndGoHome()
    end })
    b.setNegativeButton(L("کلوز", "Close"), DialogInterface.OnClickListener{ onClick = function()
        speak(L("کلوز کر دیا گیا", "Close kar diya gaya"), true)
        closeDialogAndGoHome()
    end })
    mainDialog = b.create(); applyOverlayWindowType(mainDialog); mainDialog.show()
    if not silentBanner then speak(di.fullBanner) end
end

local prevOnAccessibilityEvent = _G.onAccessibilityEvent
_G.onAccessibilityEvent = function(event)
    ensureBackgroundEngineRunning()
    checkAndTriggerBackgroundAlarms()
    if prevOnAccessibilityEvent then
        pcall(function() prevOnAccessibilityEvent(event) end)
    end
end

local prevOnServiceConnected = _G.onServiceConnected
_G.onServiceConnected = function()
    ensureBackgroundEngineRunning()
    checkAndTriggerBackgroundAlarms()
    if prevOnServiceConnected then
        pcall(function() prevOnServiceConnected() end)
    end
end

function main()
    ensureBackgroundEngineRunning()
    autoDetectLocation(true, nil)
    autoEnsureAllAdhans()
    checkAndTriggerBackgroundAlarms()
    openMainExtensionDialog(false)
end

main()