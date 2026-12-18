require "import"
import "android.widget.*"
import "android.view.*"
import "android.content.*"
import "android.speech.*"
import "android.app.*"
import "android.os.*"
import "android.media.*"
import "android.net.*"
import "android.provider.*"
import "java.net.*"
import "java.io.*"
import "java.text.*"
import "java.util.*"
import "org.json.*"

local ctx = service or this
local currentMediaPlayer = nil
local isAudioStoppedByUser = false
local activeMainDialog = nil

function safeDismissDialog(dlg)
  if dlg ~= nil then
    pcall(function()
      if dlg.isShowing() then dlg.dismiss() end
    end)
  end
end

function openShareSheetCleanly(chooser)
  stopCurrentAudio()
  local dlgToClose = activeMainDialog
  activeMainDialog = nil
  safeDismissDialog(dlgToClose)
  chooser.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
  chooser.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP)
  ctx.startActivity(chooser)
end

function stopCurrentAudio()
  isAudioStoppedByUser = true
  pcall(function()
    if currentMediaPlayer ~= nil then
      if currentMediaPlayer.isPlaying() then currentMediaPlayer.stop() end
      currentMediaPlayer.reset()
      currentMediaPlayer.release()
      currentMediaPlayer = nil
    end
  end)
end

local mainHandler = Handler(Looper.getMainLooper())
function runOnMainThread(fn)
  mainHandler.post(Runnable{ run = fn })
end

-- آسان نماز (مسلکِ حنفی) کے مطابق 6 کلمے (مع قاری MP3 آڈیو لنکس)
local SIX_KALIMAHS = {
  {1, "پہلا کلمہ طیب", "First Kalimah Tayyibah", "لَا إِلٰهَ إِلَّا اللّٰهُ مُحَمَّدٌ رَّسُوْلُ اللّٰهِ", "اللہ کے سوا کوئی معبود نہیں، محمد (صلی اللہ علیہ وآلہ وسلم) اللہ کے رسول ہیں۔", "There is no god worthy of worship except Allah, and Muhammad (peace be upon him) is the Messenger of Allah.", "https://www.thesufi.com/Islamic-Collection/Islamic_Audio_Section/6-Kalimas-in-Islam/1st-Qalma-Tayyab.MP3"},
  {2, "دوسرا کلمہ شہادت", "Second Kalimah Shahadah", "أَشْهَدُ أَنْ لَّا إِلٰهَ إِلَّا اللّٰهُ وَحْدَهٗ لَا شَرِيْكَ لَهٗ وَأَشْهَدُ أَنَّ مُحَمَّدًا عَبْدُهٗ وَرَسُوْلُهٗ", "میں گواہی دیتا ہوں کہ اللہ کے سوا کوئی معبود نہیں، وہ اکیلا ہے اس کا کوئی شریک نہیں، اور میں گواہی دیتا ہوں کہ محمد (صلی اللہ علیہ وآلہ وسلم) اللہ کے بندے اور اس کے رسول ہیں۔", "I bear witness that there is no god except Allah, alone without partner, and I bear witness that Muhammad (peace be upon him) is His servant and Messenger.", "https://www.thesufi.com/Islamic-Collection/Islamic_Audio_Section/6-Kalimas-in-Islam/2nd-Qalma-Shahada.MP3"},
  {3, "تیسرا کلمہ تمجید", "Third Kalimah Tamjeed", "سُبْحَانَ اللّٰهِ وَالْحَمْدُ لِلّٰهِ وَلَا إِلٰهَ إِلَّا اللّٰهُ وَاللّٰهُ أَكْبَرُ، وَلَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللّٰهِ الْعَلِيِّ الْعَظِيْمِ", "اللہ پاک ہے اور سب تعریفیں اللہ ہی کے لیے ہیں اور اللہ کے سوا کوئی معبود نہیں اور اللہ سب سے بڑا ہے، اور گناہوں سے بچنے کی طاقت اور نیکی کرنے کی قوت صرف اللہ ہی کی طرف سے ہے جو بہت بلند اور عظمت والا ہے۔", "Glory be to Allah, all praise is due to Allah, there is no god except Allah, and Allah is the Greatest. There is no power and no strength except with Allah, the Most High, the Most Great.", "https://www.thesufi.com/Islamic-Collection/Islamic_Audio_Section/6-Kalimas-in-Islam/3rd-Qalma-Tamjeed.MP3"},
  {4, "چوتھا کلمہ توحید", "Fourth Kalimah Tawheed", "لَا إِلٰهَ إِلَّا اللّٰهُ وَحْدَهٗ لَا شَرِيْكَ لَهٗ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ يُحْيِيْ وَيُمِيْتُ وَهُوَ حَيٌّ لَّا يَمُوْتُ أَبَدًا أَبَدًا ذُو الْجَلَالِ وَالْإِكْرَامِ بِيَدِهِ الْخَيْرُ وَهُوَ عَلٰى كُلِّ شَيْءٍ قَدِيْرٌ", "اللہ کے سوا کوئی معبود نہیں، وہ اکیلا ہے اس کا کوئی شریک نہیں، اسی کی بادشاہی ہے اور اسی کے لیے تمام تعریفیں ہیں، وہی زندہ کرتا ہے اور وہی مارتا ہے، اور وہ ہمیشہ زندہ رہنے والا ہے جسے کبھی موت نہیں آئے گی، بڑی شان اور بزرگی والا ہے، اسی کے ہاتھ میں بھلائی ہے اور وہ ہر چیز پر پوری طرح قادر ہے۔", "There is no god except Allah, alone without partner. To Him belongs the dominion and all praise. He gives life and causes death, and He is Ever-Living who will never die. Possessor of Majesty and Honor, in His hand is all goodness, and He is over all things competent.", "https://www.thesufi.com/Islamic-Collection/Islamic_Audio_Section/6-Kalimas-in-Islam/4th-Qalma-Tawheed.MP3"},
  {5, "پانچواں کلمہ استغفار", "Fifth Kalimah Istighfar", "أَسْتَغْفِرُ اللّٰهَ رَبِّيْ مِنْ كُلِّ ذَنْبٍ أَذْنَبْتُهٗ عَمَدًا أَوْ خَطَأً سِرًّا أَوْ عَلَانِيَةً وَأَتُوْبُ إِلَيْهِ مِنَ الذَّنْبِ الَّذِيْ أَعْلَمُ وَمِنَ الذَّنْبِ الَّذِيْ لَا أَعْلَمُ إِنَّكَ أَنْتَ عَلَّامُ الْغُيُوْبِ وَسَتَّارُ الْعُيُوْبِ وَغَفَّارُ الذُّنُوْبِ وَلَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللّٰهِ الْعَلِيِّ الْعَظِيْمِ", "میں اللہ سے معافی مانگتا ہوں جو میرا رب ہے، ہر اس گناہ سے جو میں نے جان بوجھ کر کیا یا بھول چوک سے، چھپ کر کیا یا ظاہر ہو کر، اور میں اس کے حضور توبہ کرتا ہوں اس گناہ سے بھی جسے میں جانتا ہوں اور اس گناہ سے بھی جسے میں نہیں جانتا۔ بے شک تو ہی غیبوں کا جاننے والا، عیبوں کا چھپانے والا اور گناہوں کا بخشنے والا ہے، اور گناہوں سے بچنے کی طاقت اور نیکی کرنے کی قوت صرف اللہ بلند و برتر ہی کی مدد سے ہے۔", "I seek forgiveness from Allah, my Lord, from every sin I committed knowingly or unknowingly, secretly or openly, and I repent to Him from the sin that I know and from the sin that I do not know. Surely You are the Knower of the unseen, the Concealer of faults, and the Forgiver of sins.", "https://www.thesufi.com/Islamic-Collection/Islamic_Audio_Section/6-Kalimas-in-Islam/5th-Qalma-Istighfar.MP3"},
  {6, "چھٹا کلمہ ردِ کفر", "Sixth Kalimah Radd-e-Kufr", "اَللّٰهُمَّ إِنِّيْ أَعُوْذُ بِكَ مِنْ أَنْ أُشْرِكَ بِكَ شَيْئًا وَّأَنَا أَعْلَمُ بِهٖ وَأَسْتَغْفِرُكَ لِمَا لَا أَعْلَمُ بِهٖ تُبْتُ عَنْهُ وَتَبَرَّأْتُ مِنَ الْكُفْرِ وَالشِّرْكِ وَالْكِذْبِ وَالْغِيْبَةِ وَالْبِدْعَةِ وَالنَّمِيْمَةِ وَالْفَوَاحِشِ وَالْبُهْتَانِ وَالْمَعَاصِيْ كُلِّهَا وَأَسْلَمْتُ وَأَقُوْلُ لَا إِلٰهَ إِلَّا اللّٰهُ مُحَمَّدٌ رَّسُوْلُ اللّٰهِ", "اے اللہ! میں تیری پناہ مانگتا ہوں اس بات سے کہ میں جان بوجھ کر کسی چیز کو تیرا شریک بناؤں، اور میں تجھ سے بخشش مانگتا ہوں اس شرک سے جسے میں نہیں جانتا، میں نے اس سے توبہ کی اور میں بیزار ہوا کفر سے، شرک سے، جھوٹ سے، غیبت سے، بدعت سے، چغلی سے، بے حیائی کے کاموں سے، بہتان لگانے سے اور تمام گناہوں سے، اور میں اسلام لایا اور میں کہتا ہوں کہ اللہ کے سوا کوئی معبود نہیں، محمد (صلی اللہ علیہ وآلہ وسلم) اللہ کے رسول ہیں۔", "O Allah! I seek refuge in You from associating anything with You knowingly, and I seek Your forgiveness for that which I do not know. I repent from it and free myself from disbelief, polytheism, falsehood, backbiting, innovation, slander, indecencies, calumny, and all sins. I submit to You and declare that there is no god except Allah, and Muhammad (peace be upon him) is the Messenger of Allah.", "https://www.thesufi.com/Islamic-Collection/Islamic_Audio_Section/6-Kalimas-in-Islam/6th-Qalma-Radde%20Kufr.MP3"}
}

-- آسان نماز (مسلکِ حنفی) کے مطابق 40 مسنون دعائیں (مع قاری MP3 آڈیو لنکس)
local MASNOON_DUAS = {
  {1, "سونے سے پہلے کی دعا", "Before Sleeping", "اَللّٰهُمَّ بِاسْمِكَ أَمُوْتُ وَأَحْيَا", "اے اللہ! میں تیرے ہی نام کے ساتھ مرتا (سوتا) ہوں اور جیتا (جاگتا) ہوں۔", "O Allah, in Your name I die and I live.", "https://www.hisnmuslim.com/audio/ar/101.mp3"},
  {2, "نیند سے بیدار ہونے کی دعا", "Upon Waking Up", "اَلْحَمْدُ لِلّٰهِ الَّذِيْ أَحْيَانَا بَعْدَ مَا أَمَاتَنَا وَإِلَيْهِ النُّشُوْرُ", "تمام تعریفیں اس اللہ کے لیے ہیں جس نے ہمیں موت (نیند) کے بعد زندگی عطا فرمائی اور اسی کی طرف لوٹ کر جانا ہے۔", "All praise is for Allah who gave us life after having taken it from us, and unto Him is the resurrection.", "https://www.hisnmuslim.com/audio/ar/1.mp3"},
  {3, "بیت الخلا جانے کی دعا", "Entering Washroom", "اَللّٰهُمَّ إِنِّيْ أَعُوْذُ بِكَ مِنَ الْخُبُثِ وَالْخَبَائِثِ", "اے اللہ! میں ناپاک جنوں اور ناپاک جنیوں کے شر سے تیری پناہ مانگتا ہوں۔", "O Allah, I seek refuge in You from male and female unclean spirits.", "https://www.hisnmuslim.com/audio/ar/10.mp3"},
  {4, "بیت الخلا سے باہر آنے کی دعا", "Leaving Washroom", "غُفْرَانَكَ الْحَمْدُ لِلّٰهِ الَّذِيْ أَذْهَبَ عَنِّي الْأَذٰى وَعَافَانِيْ", "اے اللہ! میں تیری بخشش چاہتا ہوں، تمام تعریفیں اللہ کے لیے ہیں جس نے مجھ سے تکلیف دور کی اور مجھے عافیت دی۔", "I seek Your forgiveness. All praise is due to Allah who removed harm from me and granted me relief.", "https://www.hisnmuslim.com/audio/ar/11.mp3"},
  {5, "وضو شروع کرنے کی دعا", "Before Ablution", "بِسْمِ اللّٰهِ الْعَظِيْمِ وَالْحَمْدُ لِلّٰهِ عَلٰى دِيْنِ الْإِسْلَامِ", "عظمت والے اللہ کے نام سے شروع کرتا ہوں اور تمام تعریفیں اللہ کے لیے ہیں دینِ اسلام پر۔", "In the name of Allah, the Most Great, and all praise is due to Allah for the religion of Islam.", "https://www.hisnmuslim.com/audio/ar/12.mp3"},
  {6, "وضو کے درمیان کی دعا", "During Ablution", "اَللّٰهُمَّ اغْفِرْ لِيْ ذَنْبِيْ وَوَسِّعْ لِيْ فِيْ دَارِيْ وَبَارِكْ لِيْ فِيْ رِزْقِيْ", "اے اللہ! میرے گناہ بخش دے، میرے گھر میں وسعت دے اور میرے رزق میں برکت عطا فرما۔", "O Allah, forgive my sin, expand my home for me, and bless me in my provision.", "https://www.hisnmuslim.com/audio/ar/13.mp3"},
  {7, "وضو کے بعد کی دعا", "After Ablution", "أَشْهَدُ أَنْ لَّا إِلٰهَ إِلَّا اللّٰهُ وَحْدَهٗ لَا شَرِيْكَ لَهٗ وَأَشْهَدُ أَنَّ مُحَمَّدًا عَبْدُهٗ وَرَسُوْلُهٗ اَللّٰهُمَّ اجْعَلْنِيْ مِنَ التَّوَّابِيْنَ وَاجْعَلْنِيْ مِنَ الْمُتَطَهِّرِيْنَ", "میں گواہی دیتا ہوں کہ اللہ کے سوا کوئی معبود نہیں وہ اکیلا ہے اس کا کوئی شریک نہیں اور میں گواہی دیتا ہوں کہ محمد (صلی اللہ علیہ وآلہ وسلم) اس کے بندے اور رسول ہیں۔ اے اللہ! مجھے خوب توبہ کرنے والوں میں سے بنا اور مجھے خوب پاک صاف رہنے والوں میں سے بنا۔", "I bear witness that there is no god except Allah alone without partner, and I bear witness that Muhammad is His servant and Messenger. O Allah, make me among those who repent and make me among those who purify themselves.", "https://www.hisnmuslim.com/audio/ar/14.mp3"},
  {8, "مسجد میں داخل ہونے کی دعا", "Entering Mosque", "اَللّٰهُمَّ افْتَحْ لِيْ أَبْوَابَ رَحْمَتِكَ", "اے اللہ! میرے لیے اپنی رحمت کے دروازے کھول دے۔", "O Allah, open for me the gates of Your mercy.", "https://www.hisnmuslim.com/audio/ar/20.mp3"},
  {9, "مسجد سے نکلنے کی دعا", "Leaving Mosque", "اَللّٰهُمَّ إِنِّيْ أَسْأَلُكَ مِنْ فَضْلِكَ", "اے اللہ! میں تجھ سے تیرا فضل مانگتا ہوں۔", "O Allah, I ask You from Your bounty.", "https://www.hisnmuslim.com/audio/ar/21.mp3"},
  {10, "اذان کے بعد کی دعا", "After the Adhan", "اَللّٰهُمَّ رَبَّ هٰذِهِ الدَّعْوَةِ التَّامَّةِ وَالصَّلَاةِ الْقَائِمَةِ آتِ مُحَمَّدًا الْوَسِيْلَةَ وَالْفَضِيْلَةَ وَابْعَثْهُ مَقَامًا مَّحْمُوْدًا الَّذِيْ وَعَدْتَّهٗ", "اے اللہ! اس کامل پکار اور قائم ہونے والی نماز کے رب، محمد (صلی اللہ علیہ وآلہ وسلم) کو وسیلہ اور فضیلت عطا فرما اور انہیں اس مقامِ محمود پر فائز فرما جس کا تو نے ان سے وعدہ فرمایا ہے۔", "O Allah, Lord of this perfect call and established prayer, grant Muhammad (peace be upon him) the Wasilah and superiority, and raise him to the praised station that You have promised him.", "https://www.hisnmuslim.com/audio/ar/26.mp3"},
  {11, "کھانا کھانے سے پہلے کی دعا", "Before Eating", "بِسْمِ اللّٰهِ وَعَلٰى بَرَكَةِ اللّٰهِ", "اللہ کے نام سے اور اللہ کی برکت پر (کھانا شروع کرتا ہوں)۔", "In the name of Allah and with the blessings of Allah.", "https://www.hisnmuslim.com/audio/ar/178.mp3"},
  {12, "کھانے کے درمیان کی دعا (جب شروع میں بھول جائیں)", "If Forgot Bismillah", "بِسْمِ اللّٰهِ أَوَّلَهٗ وَآخِرَهٗ", "اللہ کے نام سے اس کے شروع میں اور اس کے آخر میں۔", "In the name of Allah at its beginning and at its end.", "https://www.hisnmuslim.com/audio/ar/179.mp3"},
  {13, "کھانا کھانے کے بعد کی دعا", "After Eating", "اَلْحَمْدُ لِلّٰهِ الَّذِيْ أَطْعَمَنَا وَسَقَانَا وَجَعَلَنَا مُسْلِمِيْنَ", "تمام تعریفیں اس اللہ کے لیے ہیں جس نے ہمیں کھلایا اور پلایا اور ہمیں مسلمان بنایا۔", "All praise is due to Allah who fed us, gave us drink, and made us Muslims.", "https://www.hisnmuslim.com/audio/ar/181.mp3"},
  {14, "دعوت کھانے کے بعد میزبان کے لیے دعا", "Prayer for the Host", "اَللّٰهُمَّ أَطْعِمْ مَنْ أَطْعَمَنِيْ وَاسْقِ مَنْ سَقَانِيْ", "اے اللہ! تو اسے کھلا جس نے مجھے کھلایا اور اسے پلا جس نے مجھے پلایا۔", "O Allah, feed the one who fed me and give drink to the one who gave me drink.", "https://www.hisnmuslim.com/audio/ar/184.mp3"},
  {15, "دودھ پینے کے بعد کی دعا", "After Drinking Milk", "اَللّٰهُمَّ بَارِكْ لَنَا فِيْهِ وَزِدْنَا مِنْهُ", "اے اللہ! ہمارے لیے اس میں برکت عطا فرما اور ہمیں اس سے زیادہ عنایت فرما۔", "O Allah, bless it for us and give us more of it.", "https://www.hisnmuslim.com/audio/ar/187.mp3"},
  {16, "پانی پینے کے بعد کی دعا", "After Drinking Water", "اَلْحَمْدُ لِلّٰهِ الَّذِيْ سَقَانَا عَذْبًا فُرَاتًا بِرَحْمَتِهٖ وَلَمْ يَجْعَلْهُ مِلْحًا أُجَاجًا بِذُنُوْبِنَا", "تمام تعریفیں اس اللہ کے لیے ہیں جس نے اپنی رحمت سے ہمیں میٹھا خوشگوار پانی پلایا اور ہمارے گناہوں کی وجہ سے اسے کھارا کڑوا نہیں بنایا۔", "All praise is due to Allah who gave us sweet, fresh water to drink by His mercy and did not make it salty and bitter due to our sins.", "https://www.hisnmuslim.com/audio/ar/181.mp3"},
  {17, "گھر سے نکلنے کی دعا", "Leaving the House", "بِسْمِ اللّٰهِ تَوَكَّلْتُ عَلَى اللّٰهِ وَلَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللّٰهِ", "اللہ کے نام سے، میں نے اللہ پر بھروسہ کیا، اور گناہوں سے بچنے کی طاقت اور نیکی کرنے کی قوت صرف اللہ ہی کی طرف سے ہے۔", "In the name of Allah, I place my trust in Allah, and there is no power and no strength except with Allah.", "https://www.hisnmuslim.com/audio/ar/16.mp3"},
  {18, "گھر میں داخل ہونے کی دعا", "Entering the House", "اَللّٰهُمَّ إِنِّيْ أَسْأَلُكَ خَيْرَ الْمَوْلِجِ وَخَيْرَ الْمَخْرَجِ بِسْمِ اللّٰهِ وَلَجْنَا وَبِسْمِ اللّٰهِ خَرَجْنَا وَعَلَى اللّٰهِ رَبِّنَا تَوَكَّلْنَا", "اے اللہ! میں تجھ سے اندر آنے کی بھلائی اور باہر جانے کی بھلائی مانگتا ہوں، اللہ کے نام سے ہم داخل ہوئے اور اللہ کے نام سے ہم نکلے اور اپنے رب اللہ ہی پر ہم نے بھروسہ کیا۔", "O Allah, I ask You for the goodness of entering and the goodness of leaving. In the name of Allah we enter, in the name of Allah we leave, and upon Allah our Lord we rely.", "https://www.hisnmuslim.com/audio/ar/18.mp3"},
  {19, "نیا کپڑا پہننے کی دعا", "Wearing New Clothes", "اَلْحَمْدُ لِلّٰهِ الَّذِيْ كَسَانِيْ هٰذَا وَرَزَقَنِيْهِ مِنْ غَيْرِ حَوْلٍ مِّنِّيْ وَلَا قُوَّةٍ", "تمام تعریفیں اس اللہ کے لیے ہیں جس نے مجھے یہ لباس پہنایا اور میری کسی طاقت و قوت کے بغیر مجھے یہ عطا فرمایا۔", "All praise is due to Allah who has clothed me with this and provided it for me without any power or might from myself.", "https://www.hisnmuslim.com/audio/ar/6.mp3"},
  {20, "آئینہ دیکھنے کی دعا", "Looking in the Mirror", "اَللّٰهُمَّ أَنْتَ حَسَّنْتَ خَلْقِيْ فَحَسِّنْ خُلُقِيْ", "اے اللہ! تو نے میری صورت اچھی بنائی ہے، پس میرے اخلاق بھی اچھے بنا دے۔", "O Allah, just as You have made my outward form good, make my character good as well.", "https://www.hisnmuslim.com/audio/ar/7.mp3"},
  {21, "سواری پر بیٹھنے کی دعا", "Riding a Vehicle", "بِسْمِ اللّٰهِ سُبْحَانَ الَّذِيْ سَخَّرَ لَنَا هٰذَا وَمَا كُنَّا لَهٗ مُقْرِنِيْنَ وَإِنَّا إِلٰى رَبِّنَا لَمُنْقَلِبُوْنَ", "اللہ کے نام سے، پاک ہے وہ ذات جس نے اس سواری کو ہمارے بس میں کر دیا حالانکہ ہم اسے قابو میں لانے والے نہ تھے، اور بے شک ہم اپنے رب ہی کی طرف لوٹ کر جانے والے ہیں۔", "In the name of Allah. Glory be to Him who has subjected this to us, and we could never have it by our efforts, and surely to our Lord we shall return.", "https://www.hisnmuslim.com/audio/ar/206.mp3"},
  {22, "سفر سے واپسی کی دعا", "Returning from Journey", "آئِبُوْنَ تَائِبُوْنَ عَابِدُوْنَ لِرَبِّنَا حَامِدُوْنَ", "ہم واپس لوٹنے والے ہیں، توبہ کرنے والے ہیں، عبادت کرنے والے ہیں اور اپنے رب کی حمد بیان کرنے والے ہیں۔", "We are returning, repenting, worshipping, and praising our Lord.", "https://www.hisnmuslim.com/audio/ar/215.mp3"},
  {23, "چھینک آنے پر پڑھنے کی دعا", "When Sneezing", "اَلْحَمْدُ لِلّٰهِ رَبِّ الْعَالَمِيْنَ", "تمام تعریفیں اللہ رب العالمین کے لیے ہیں۔", "All praise is due to Allah, Lord of all the worlds.", "https://www.hisnmuslim.com/audio/ar/191.mp3"},
  {24, "چھینک سننے والے کا جواب", "Reply to Sneezer", "يَرْحَمُكَ اللّٰهُ", "اللہ تم پر رحم فرمائے۔", "May Allah have mercy on you.", "https://www.hisnmuslim.com/audio/ar/192.mp3"},
  {25, "چھینکنے والے کا جوابی کلمہ", "Sneezer's Response", "يَهْدِيْكُمُ اللّٰهُ وَيُصْلِحُ بَالَكُمْ", "اللہ تمہیں ہدایت دے اور تمہارے حال کی اصلاح فرمائے۔", "May Allah guide you and rectify your condition.", "https://www.hisnmuslim.com/audio/ar/193.mp3"},
  {26, "مریض کی عیادت کی دعا", "Visiting the Sick", "لَا بَأْسَ طَهُوْرٌ إِنْ شَاءَ اللّٰهُ", "کوئی حرج نہیں، ان شاء اللہ یہ بیماری گناہوں سے پاک کرنے والی ہے۔", "No harm, it is a purification from sins, if Allah wills.", "https://www.hisnmuslim.com/audio/ar/147.mp3"},
  {27, "عیادت کے وقت سات مرتبہ پڑھنے کی دعا", "7 Times for the Sick", "أَسْأَلُ اللّٰهَ الْعَظِيْمَ رَبَّ الْعَرْشِ الْعَظِيْمِ أَنْ يَّشْفِيَكَ", "میں عظمت والے اللہ سے سوال کرتا ہوں جو عرشِ عظیم کا رب ہے کہ وہ تمہیں شفا عطا فرمائے۔", "I ask Allah the Almighty, Lord of the Mighty Throne, to heal you.", "https://www.hisnmuslim.com/audio/ar/148.mp3"},
  {28, "مصیبت کے وقت کی دعا", "At Time of Calamity", "إِنَّا لِلّٰهِ وَإِنَّا إِلَيْهِ رَاجِعُوْنَ اَللّٰهُمَّ أْجُرْنِيْ فِيْ مُصِيْبَتِيْ وَأَخْلِفْ لِيْ خَيْرًا مِّنْهَا", "بے شک ہم اللہ ہی کے ہیں اور ہم اسی کی طرف لوٹ کر جانے والے ہیں۔ اے اللہ! مجھے میری اس مصیبت میں اجر عطا فرما اور مجھے اس کا بہتر نعم البدل عطا فرما۔", "Indeed we belong to Allah, and indeed to Him we will return. O Allah, reward me in my affliction and replace it for me with something better.", "https://www.hisnmuslim.com/audio/ar/124.mp3"},
  {29, "قرض سے نجات کی دعا", "Relief from Debt", "اَللّٰهُمَّ اكْفِنِيْ بِحَلَالِكَ عَنْ حَرَامِكَ وَأَغْنِنِيْ بِفَضْلِكَ عَمَّنْ سِوَاكَ", "اے اللہ! مجھے اپنے حلال کے ذریعے اپنے حرام سے بے نیاز کر دے اور اپنے فضل سے مجھے اپنے سوا ہر ایک سے بے پروا کر دے۔", "O Allah, suffice me with Your lawful provision against Your unlawful, and enrich me by Your grace from needing anyone besides You.", "https://www.hisnmuslim.com/audio/ar/127.mp3"},
  {30, "غم اور پریشانی دور کرنے کی دعا", "Relief from Worry & Debt", "اَللّٰهُمَّ إِنِّيْ أَعُوْذُ بِكَ مِنَ الْهَمِّ وَالْحَزَنِ وَالْعَجْزِ وَالْكَسَلِ وَالْبُخْلِ وَالْجُبْنِ وَضَلَعِ الدَّيْنِ وَغَلَبَةِ الرِّجَالِ", "اے اللہ! میں غم اور رنج سے، عاجزی اور سستی سے، بخل اور بزدلی سے، قرض کے بوجھ اور لوگوں کے غلبے سے تیری پناہ مانگتا ہوں۔", "O Allah, I seek refuge in You from worry and grief, incapacity and laziness, miserliness and cowardice, the burden of debt, and being overpowered by men.", "https://www.hisnmuslim.com/audio/ar/121.mp3"},
  {31, "غصہ آنے پر پڑھنے کی دعا", "When Angry", "أَعُوْذُ بِاللّٰهِ مِنَ الشَّيْطَانِ الرَّجِيْمِ", "میں شیطان مردود سے اللہ کی پناہ مانگتا ہوں۔", "I seek refuge in Allah from the accursed Satan.", "https://www.hisnmuslim.com/audio/ar/138.mp3"},
  {32, "بارش ہوتے وقت کی دعا", "When It Rains", "اَللّٰهُمَّ صَيِّبًا نَّافِعًا", "اے اللہ! اسے نفع بخش بارش بنا دے۔", "O Allah, make it a beneficial rain.", "https://www.hisnmuslim.com/audio/ar/171.mp3"},
  {33, "نیا چاند دیکھنے کی دعا", "Seeing New Moon", "اَللّٰهُمَّ أَهِلَّهٗ عَلَيْنَا بِالْيُمْنِ وَالْإِيْمَانِ وَالسَّلَامَةِ وَالْإِسْلَامِ رَبِّيْ وَرَبُّكَ اللّٰهُ", "اے اللہ! اس چاند کو ہم پر برکت، ایمان، سلامتی اور اسلام کے ساتھ طلوع فرما، (اے چاند) میرا اور تیرا رب اللہ ہے۔", "O Allah, let this moon appear over us with security, faith, peace, and Islam. My Lord and your Lord is Allah.", "https://www.hisnmuslim.com/audio/ar/165.mp3"},
  {34, "روزہ افطار کرنے کی دعا", "Breaking Fast (Iftar)", "اَللّٰهُمَّ إِنِّيْ لَكَ صُمْتُ وَبِكَ آمَنْتُ وَعَلَيْكَ تَوَكَّلْتُ وَعَلٰى رِزْقِكَ أَفْطَرْتُ", "اے اللہ! میں نے تیرے ہی لیے روزہ رکھا اور تجھ پر ایمان لایا اور تجھ پر بھروسہ کیا اور تیرے دیے ہوئے رزق سے افطار کیا۔", "O Allah, for You I have fasted, in You I believe, upon You I rely, and with Your provision I break my fast.", "https://www.hisnmuslim.com/audio/ar/176.mp3"},
  {35, "شبِ قدر کی دعا", "Laylatul Qadr Dua", "اَللّٰهُمَّ إِنَّكَ عَفُوٌّ تُحِبُّ الْعَفْوَ فَاعْفُ عَنِّيْ", "اے اللہ! بے شک تو بہت معاف کرنے والا ہے، معاف کرنے کو پسند کرتا ہے، پس مجھے معاف فرما دے۔", "O Allah, indeed You are Pardoning and love to pardon, so pardon me.", "https://www.hisnmuslim.com/audio/ar/227.mp3"},
  {36, "علم میں اضافے کی دعا", "Increase in Knowledge", "رَبِّ زِدْنِيْ عِلْمًا", "اے میرے رب! میرے علم میں اضافہ فرما۔", "My Lord, increase me in knowledge.", "https://cdn.islamic.network/quran/audio/128/ar.alafasy/2462.mp3"},
  {37, "والدین کے لیے دعا", "Prayer for Parents", "رَبِّ ارْحَمْهُمَا كَمَا رَبَّيَانِيْ صَغِيْرًا", "اے میرے رب! ان دونوں (ماں باپ) پر رحم فرما جیسا کہ انہوں نے بچپن میں میری پرورش کی۔", "My Lord, have mercy upon them both as they brought me up when I was small.", "https://cdn.islamic.network/quran/audio/128/ar.alafasy/2053.mp3"},
  {38, "قبرستان میں داخل ہونے کی دعا", "Visiting Graveyard", "اَلسَّلَامُ عَلَيْكُمْ أَهْلَ الدِّيَارِ مِنَ الْمُؤْمِنِيْنَ وَالْمُسْلِمِيْنَ وَإِنَّا إِنْ شَاءَ اللّٰهُ بِكُمْ لَلَاحِقُوْنَ نَسْأَلُ اللّٰهَ لَنَا وَلَكُمُ الْعَافِيَةَ", "سلامتی ہو تم پر اے ان گھروں (قبروں) کے رہنے والے مومنو اور مسلمانو! اور بے شک ہم بھی ان شاء اللہ تم سے آ ملنے والے ہیں، ہم اللہ سے اپنے لیے اور تمہارے لیے عافیت مانگتے ہیں۔", "Peace be upon you, O inhabitants of these abodes among the believers and Muslims. Indeed we, if Allah wills, will join you. We ask Allah for well-being for us and for you.", "https://www.hisnmuslim.com/audio/ar/161.mp3"},
  {39, "مجلس سے اٹھتے وقت (کفارہ مجلس) کی دعا", "End of a Gathering", "سُبْحَانَكَ اللّٰهُمَّ وَبِحَمْدِكَ أَشْهَدُ أَنْ لَّا إِلٰهَ إِلَّا أَنْتَ أَسْتَغْفِرُكَ وَأَتُوْبُ إِلَيْكَ", "اے اللہ! تو پاک ہے اپنی تمام تعریفوں کے ساتھ، میں گواہی دیتا ہوں کہ تیرے سوا کوئی معبود نہیں، میں تجھ سے بخشش مانگتا ہوں اور تیرے حضور توبہ کرتا ہوں۔", "Glory be to You, O Allah, and all praise is Yours. I bear witness that there is no god except You. I seek Your forgiveness and repent to You.", "https://www.hisnmuslim.com/audio/ar/196.mp3"},
  {40, "دنیا و آخرت کی بھلائی کی جامع دعا", "Good in Both Worlds", "رَبَّنَا آتِنَا فِي الدُّنْيَا حَسَنَةً وَّفِي الْآخِرَةِ حَسَنَةً وَّقِنَا عَذَابَ النَّارِ", "اے ہمارے رب! ہمیں دنیا میں بھی بھلائی عطا فرما اور آخرت میں بھی بھلائی عطا فرما اور ہمیں آگ کے عذاب سے بچا لے۔", "Our Lord, give us in this world that which is good and in the Hereafter that which is good, and protect us from the punishment of the Fire.", "https://cdn.islamic.network/quran/audio/128/ar.alafasy/208.mp3"}
}

-- تمام 114 سورتوں کی فہرست
local SURAH_MENU_ITEMS = {
  "1. الفاتحة - Al-Fatihah", "2. البقرة - Al-Baqarah", "3. آل عمران - Ali 'Imran", "4. النساء - An-Nisa", "5. المائدة - Al-Ma'idah", "6. الأنعام - Al-An'am",
  "7. الأعراف - Al-A'raf", "8. الأنفال - Al-Anfal", "9. التوبة - At-Tawbah", "10. يونس - Yunus", "11. هود - Hud", "12. يوسف - Yusuf",
  "13. الرعد - Ar-Ra'd", "14. إبراهيم - Ibrahim", "15. الحجر - Al-Hijr", "16. النحل - An-Nahl", "17. الإسراء - Al-Isra", "18. الكهف - Al-Kahf",
  "19. مريم - Maryam", "20. طه - Taha", "21. الأنبياء - Al-Anbya", "22. الحج - Al-Hajj", "23. المؤمنون - Al-Mu'minun", "24. النور - An-Nur",
  "25. الفرقان - Al-Furqan", "26. الشعراء - Ash-Shu'ara", "27. النمل - An-Naml", "28. القصص - Al-Qasas", "29. العنكبوت - Al-'Ankabut", "30. الروم - Ar-Rum",
  "31. لقمان - Luqman", "32. السجدة - As-Sajdah", "33. الأحزاب - Al-Ahzab", "34. سبأ - Saba", "35. فاطر - Fatir", "36. يس - Ya-Sin",
  "37. الصافات - As-Saffat", "38. ص - Sad", "39. الزمر - Az-Zumar", "40. غافر - Ghafir", "41. فصلت - Fussilat", "42. الشورى - Ash-Shuraa",
  "43. الزخرف - Az-Zukhruf", "44. الدخان - Ad-Dukhan", "45. الجاثية - Al-Jathiyah", "46. الأحقاف - Al-Ahqaf", "47. محمد - Muhammad", "48. الفتح - Al-Fath",
  "49. الحجرات - Al-Hujurat", "50. ق - Qaf", "51. الذاريات - Adh-Dhariyat", "52. الطور - At-Tur", "53. النجم - An-Najm", "54. القمر - Al-Qamar",
  "55. الرحمن - Ar-Rahman", "56. الواقعة - Al-Waqi'ah", "57. الحديد - Al-Hadid", "58. المجادلة - Al-Mujadila", "59. الحشر - Al-Hashr", "60. الممتحنة - Al-Mumtahanah",
  "61. الصف - As-Saf", "62. الجمعة - Al-Jumu'ah", "63. المنافقون - Al-Munafiqun", "64. التغابن - At-Taghabun", "65. الطلاق - At-Talaq", "66. التحريم - At-Tahrim",
  "67. الملك - Al-Mulk", "68. القلم - Al-Qalam", "69. الحاقة - Al-Haqqah", "70. المعارج - Al-Ma'arij", "71. نوح - Nuh", "72. الجن - Al-Jinn",
  "73. المزمل - Al-Muzzammil", "74. المدثر - Al-Muddaththir", "75. القيامة - Al-Qiyamah", "76. الإنسان - Al-Insan", "77. المرسلات - Al-Mursalat", "78. النبأ - An-Naba",
  "79. النازعات - An-Nazi'at", "80. عبس - 'Abasa", "81. التكوير - At-Takwir", "82. الانفطار - Al-Infitar", "83. المطففين - Al-Mutaffifin", "84. الانشقاق - Al-Inshiqaq",
  "85. البروج - Al-Buruj", "86. الطارق - At-Tariq", "87. الأعلى - Al-A'la", "88. الغاشية - Al-Ghashiyah", "89. الفجر - Al-Fajr", "90. البلد - Al-Balad",
  "91. الشمس - Ash-Shams", "92. الليل - Al-Layl", "93. الضحى - Ad-Duhaa", "94. الشرح - Ash-Sharh", "95. التين - At-Tin", "96. العلق - Al-'Alaq",
  "97. القدر - Al-Qadr", "98. البينة - Al-Bayyinah", "99. الزلزلة - Az-Zalzalah", "100. العاديات - Al-'Adiyat", "101. القارعة - Al-Qari'ah", "102. التكاثر - At-Takathur",
  "103. العصر - Al-'Asr", "104. الهمزة - Al-Humazah", "105. الفيل - Al-Fil", "106. قريش - Quraysh", "107. الماعون - Al-Ma'un", "108. الكوثر - Al-Kawthar",
  "109. الكافرون - Al-Kafirun", "110. النصر - An-Nasr", "111. المسد - Al-Masad", "112. الإخلاص - Al-Ikhlas", "113. الفلق - Al-Falaq", "114. الناس - Al-Nas"
}

-- بغیر ہوم اسکرین پر فوکس گئے صاف لسٹ ڈائیلاگ دکھانے کا مددگار فنکشن
function showCleanListDialog(titleText, itemsList, onItemSelect, neutralText, onNeutralClick, negativeText, onNegativeClick)
  runOnMainThread(function()
    pcall(function()
      stopCurrentAudio()
      local oldDialog = activeMainDialog
      local dlgRef = nil

      local container = LinearLayout(ctx)
      container.setOrientation(LinearLayout.VERTICAL)
      container.setPadding(20, 20, 20, 20)

      local lv = ListView(ctx)
      local adapter = ArrayAdapter(ctx, android.R.layout.simple_list_item_1, itemsList)
      lv.setAdapter(adapter)
      lv.setOnItemClickListener(AdapterView.OnItemClickListener{
        onItemClick = function(parent, view, position, id)
          onItemSelect(position, dlgRef)
        end
      })

      local lp = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, 0, 1.0)
      container.addView(lv, lp)

      local builder = AlertDialog.Builder(ctx, android.R.style.Theme_DeviceDefault_Dialog_Alert)
      builder.setTitle(titleText)
      builder.setView(container)

      if negativeText ~= nil and onNegativeClick ~= nil then
        builder.setNegativeButton(negativeText, DialogInterface.OnClickListener{
          onClick = function() onNegativeClick(dlgRef) end
        })
      end
      if neutralText ~= nil and onNeutralClick ~= nil then
        builder.setNeutralButton(neutralText, DialogInterface.OnClickListener{
          onClick = function() onNeutralClick(dlgRef) end
        })
      end
      builder.setPositiveButton("بند کریں / Close", DialogInterface.OnClickListener{
        onClick = function()
          stopCurrentAudio()
          if activeMainDialog == dlgRef then activeMainDialog = nil end
        end
      })

      dlgRef = builder.create()
      dlgRef.getWindow().setType(WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY)
      dlgRef.show()
      activeMainDialog = dlgRef

      if oldDialog ~= nil and oldDialog ~= dlgRef then
        mainHandler.postDelayed(Runnable{ run = function() safeDismissDialog(oldDialog) end }, 120)
      end
    end)
  end)
end

-- قاری کی آواز میں کلمے یا دعا کی MP3 آڈیو چلانے کا فنکشن
function playDirectMp3Audio(mp3Url, stopBtn)
  stopCurrentAudio()
  isAudioStoppedByUser = false
  if ctx.speak then ctx.speak("قاری کی آواز میں آڈیو لوڈ ہو رہی ہے") end

  runOnMainThread(function()
    local ok, err = pcall(function()
      local mp = MediaPlayer()
      mp.setAudioStreamType(AudioManager.STREAM_MUSIC)
      mp.setDataSource(mp3Url)
      mp.setOnPreparedListener(MediaPlayer.OnPreparedListener{
        onPrepared = function(player)
          if isAudioStoppedByUser then stopCurrentAudio() return end
          player.start()
          if stopBtn ~= nil then stopBtn.setVisibility(View.VISIBLE) end
        end
      })
      mp.setOnCompletionListener(MediaPlayer.OnCompletionListener{
        onCompletion = function(player)
          pcall(function() player.reset() player.release() end)
          currentMediaPlayer = nil
          if stopBtn ~= nil then stopBtn.setVisibility(View.GONE) end
        end
      })
      mp.setOnErrorListener(MediaPlayer.OnErrorListener{
        onError = function(player, what, extra)
          stopCurrentAudio()
          if stopBtn ~= nil then stopBtn.setVisibility(View.GONE) end
          if ctx.speak then ctx.speak("آڈیو چلانے میں خرابی پیش آئی، انٹرنیٹ چیک کریں") end
          return true
        end
      })
      currentMediaPlayer = mp
      mp.prepareAsync()
    end)
    if not ok then showErrorDialog("آڈیو ایرر / Audio Error", tostring(err)) end
  end)
end

-- کلمہ یا مسنون دعا کا مکمل ڈائیلاگ (قاری آڈیو، کاپی، شیئر اور MP3 سیو کے ساتھ)
function showIslamicDetailDialog(entry, categoryType)
  runOnMainThread(function()
    pcall(function()
      stopCurrentAudio()
      local oldDialog = activeMainDialog
      local no, titleUr, titleEn, arabicTxt, urduTxt, englishTxt, mp3Url = entry[1], entry[2], entry[3], entry[4], entry[5], entry[6], entry[7]
      local urduShown = false
      local englishShown = false
      local dialogRef = nil

      local catLabel = (categoryType == "kalimah") and "چھ کلمے / Six Kalimahs" or "مسنون دعائیں (آسان نماز) / Masnoon Duas"
      local headerInfo = string.format("%s\nنمبر %d: %s (%s)\n\n", catLabel, no, titleUr, titleEn)

      local function buildFullCopyText()
        local txt = headerInfo .. "عربی متن:\n" .. arabicTxt
        if urduShown then txt = txt .. "\n\nاردو ترجمہ:\n" .. urduTxt end
        if englishShown then txt = txt .. "\n\nEnglish Translation:\n" .. englishTxt end
        return txt
      end

      local scroll = ScrollView(ctx)
      local layout = LinearLayout(ctx)
      layout.setOrientation(LinearLayout.VERTICAL)
      layout.setPadding(40, 40, 40, 40)

      local topCloseBtn = Button(ctx)
      topCloseBtn.setText("بند کریں / Close")
      topCloseBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          stopCurrentAudio()
          safeDismissDialog(dialogRef)
          if activeMainDialog == dialogRef then activeMainDialog = nil end
        end
      })
      layout.addView(topCloseBtn)

      local navRow = LinearLayout(ctx)
      navRow.setOrientation(LinearLayout.HORIZONTAL)

      local backCatBtn = Button(ctx)
      backCatBtn.setText((categoryType == "kalimah") and "کلموں کی فہرست / Kalimahs" or "دعاؤں کی فہرست / Duas")
      backCatBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          stopCurrentAudio()
          if categoryType == "kalimah" then showKalimahListDialog() else showDuaListDialog() end
        end
      })
      navRow.addView(backCatBtn)

      local mainMenuBtn = Button(ctx)
      mainMenuBtn.setText("مرکزی فہرست / Main Menu")
      mainMenuBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          stopCurrentAudio()
          showSurahListDialog()
        end
      })
      navRow.addView(mainMenuBtn)
      layout.addView(navRow)

      local tv = TextView(ctx)
      tv.setText(arabicTxt)
      pcall(function() tv.setTextLocale(Locale("ar", "SA")) end)
      tv.setTextSize(19)
      tv.setPadding(0, 20, 0, 0)
      tv.setTextIsSelectable(true)
      layout.addView(tv)

      local urTv = TextView(ctx)
      urTv.setText(urduTxt)
      pcall(function() urTv.setTextLocale(Locale("ur", "PK")) end)
      urTv.setTextSize(17)
      urTv.setPadding(0, 15, 0, 0)
      urTv.setTextIsSelectable(true)
      urTv.setVisibility(View.GONE)
      layout.addView(urTv)

      local enTv = TextView(ctx)
      enTv.setText(englishTxt)
      pcall(function() enTv.setTextLocale(Locale.US) end)
      enTv.setTextSize(16)
      enTv.setPadding(0, 15, 0, 0)
      enTv.setTextIsSelectable(true)
      enTv.setVisibility(View.GONE)
      layout.addView(enTv)

      local copyShareRow = LinearLayout(ctx)
      copyShareRow.setOrientation(LinearLayout.HORIZONTAL)
      copyShareRow.setPadding(0, 25, 0, 0)

      local copyBtn = Button(ctx)
      copyBtn.setText("کاپی کریں / Copy")
      copyBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          local clipboard = ctx.getSystemService(Context.CLIPBOARD_SERVICE)
          clipboard.setPrimaryClip(ClipData.newPlainText(titleEn, buildFullCopyText()))
          if ctx.speak then ctx.speak("کاپی کر لیا گیا ہے") end
        end
      })
      copyShareRow.addView(copyBtn)

      local shareBtn = Button(ctx)
      shareBtn.setText("شیئر کریں / Share")
      shareBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          local sendIntent = Intent(Intent.ACTION_SEND)
          sendIntent.putExtra(Intent.EXTRA_TEXT, buildFullCopyText())
          sendIntent.setType("text/plain")
          local chooser = Intent.createChooser(sendIntent, "شیئر کریں / Share")
          openShareSheetCleanly(chooser)
        end
      })
      copyShareRow.addView(shareBtn)
      layout.addView(copyShareRow)

      local urRow = LinearLayout(ctx)
      urRow.setOrientation(LinearLayout.HORIZONTAL)
      urRow.setPadding(0, 15, 0, 0)

      local copyUrBtn = Button(ctx)
      copyUrBtn.setText("Copy Urdu")
      copyUrBtn.setVisibility(View.GONE)
      copyUrBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          local clipboard = ctx.getSystemService(Context.CLIPBOARD_SERVICE)
          clipboard.setPrimaryClip(ClipData.newPlainText("Urdu", titleUr .. "\n\n" .. urduTxt))
          if ctx.speak then ctx.speak("اردو ترجمہ کاپی ہو گیا ہے") end
        end
      })

      local urToggleBtn = Button(ctx)
      urToggleBtn.setText("اردو ترجمہ / Urdu Translation")
      urToggleBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          if not urduShown then
            urduShown = true
            urTv.setVisibility(View.VISIBLE)
            urToggleBtn.setText("اردو ترجمہ چھپائیں / Hide Urdu")
            copyUrBtn.setVisibility(View.VISIBLE)
          else
            urduShown = false
            urTv.setVisibility(View.GONE)
            urToggleBtn.setText("اردو ترجمہ / Urdu Translation")
            copyUrBtn.setVisibility(View.GONE)
          end
        end
      })
      urRow.addView(urToggleBtn)
      urRow.addView(copyUrBtn)
      layout.addView(urRow)

      local enRow = LinearLayout(ctx)
      enRow.setOrientation(LinearLayout.HORIZONTAL)
      enRow.setPadding(0, 15, 0, 0)

      local copyEnBtn = Button(ctx)
      copyEnBtn.setText("Copy English")
      copyEnBtn.setVisibility(View.GONE)
      copyEnBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          local clipboard = ctx.getSystemService(Context.CLIPBOARD_SERVICE)
          clipboard.setPrimaryClip(ClipData.newPlainText("English", titleEn .. "\n\n" .. englishTxt))
          if ctx.speak then ctx.speak("انگلش ترجمہ کاپی ہو گیا ہے") end
        end
      })

      local enToggleBtn = Button(ctx)
      enToggleBtn.setText("English Translation")
      enToggleBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          if not englishShown then
            englishShown = true
            enTv.setVisibility(View.VISIBLE)
            enToggleBtn.setText("Hide English")
            copyEnBtn.setVisibility(View.VISIBLE)
          else
            englishShown = false
            enTv.setVisibility(View.GONE)
            enToggleBtn.setText("English Translation")
            copyEnBtn.setVisibility(View.GONE)
          end
        end
      })
      enRow.addView(enToggleBtn)
      enRow.addView(copyEnBtn)
      layout.addView(enRow)

      local audioLbl = TextView(ctx)
      audioLbl.setText("قاری کی آواز میں تلاوت سنیں:")
      audioLbl.setTextSize(16)
      audioLbl.setPadding(0, 25, 0, 10)
      layout.addView(audioLbl)

      local playCtrlRow = LinearLayout(ctx)
      playCtrlRow.setOrientation(LinearLayout.HORIZONTAL)

      local stopBtn = Button(ctx)
      stopBtn.setText("تلاوت روکیں / Stop Audio")
      stopBtn.setVisibility(View.GONE)
      stopBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          stopCurrentAudio()
          stopBtn.setVisibility(View.GONE)
        end
      })

      local playBtn = Button(ctx)
      playBtn.setText("قاری کی آواز میں سنیں / Play Qari Audio")
      playBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          playDirectMp3Audio(mp3Url, stopBtn)
        end
      })

      playCtrlRow.addView(playBtn)
      playCtrlRow.addView(stopBtn)
      layout.addView(playCtrlRow)

      scroll.addView(layout)

      dialogRef = AlertDialog.Builder(ctx, android.R.style.Theme_DeviceDefault_Dialog_Alert)
        .setTitle(titleUr)
        .setView(scroll)
        .setPositiveButton("بند کریں / Close", DialogInterface.OnClickListener{
          onClick = function()
            stopCurrentAudio()
            if activeMainDialog == dialogRef then activeMainDialog = nil end
          end
        })
        .create()

      dialogRef.setOnDismissListener(DialogInterface.OnDismissListener{
        onDismiss = function()
          stopCurrentAudio()
          if activeMainDialog == dialogRef then activeMainDialog = nil end
        end
      })
      dialogRef.getWindow().setType(WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY)
      dialogRef.show()
      activeMainDialog = dialogRef

      if oldDialog ~= nil and oldDialog ~= dialogRef then
        mainHandler.postDelayed(Runnable{ run = function() safeDismissDialog(oldDialog) end }, 120)
      end
    end)
  end)
end

function showKalimahListDialog()
  local menuItems = {}
  for _, k in ipairs(SIX_KALIMAHS) do
    table.insert(menuItems, tostring(k[1]) .. ". " .. k[2] .. " - " .. k[3])
  end
  showCleanListDialog(
    "چھ کلمے (آسان نماز) / Six Kalimahs",
    menuItems,
    function(which)
      local chosen = SIX_KALIMAHS[which + 1]
      if chosen ~= nil then showIslamicDetailDialog(chosen, "kalimah") end
    end,
    "سورتوں کی فہرست / Surah List",
    function() showSurahListDialog() end,
    nil,
    nil
  )
end

function showDuaListDialog()
  local menuItems = {}
  for _, d in ipairs(MASNOON_DUAS) do
    table.insert(menuItems, tostring(d[1]) .. ". " .. d[2] .. " - " .. d[3])
  end
  showCleanListDialog(
    "40 مسنون دعائیں (آسان نماز) / Masnoon Duas",
    menuItems,
    function(which)
      local chosen = MASNOON_DUAS[which + 1]
      if chosen ~= nil then showIslamicDetailDialog(chosen, "dua") end
    end,
    "سورتوں کی فہرست / Surah List",
    function() showSurahListDialog() end,
    nil,
    nil
  )
end

-- مرکزی فہرست: 6 کلمے، 40 مسنون دعائیں اور 114 سورتیں
function showSurahListDialog()
  local combinedItems = {
    "★ 6 کلمے (آسان نماز) / Six Kalimahs (1-6)",
    "★ 40 مسنون دعائیں (آسان نماز) / 40 Masnoon Duas (1-40)"
  }
  for _, s in ipairs(SURAH_MENU_ITEMS) do
    table.insert(combinedItems, s)
  end

  showCleanListDialog(
    "قرآن پاک، 40 مسنون دعائیں اور 6 کلمے",
    combinedItems,
    function(which)
      if which == 0 then
        showKalimahListDialog()
      elseif which == 1 then
        showDuaListDialog()
      else
        local selectedSurahNo = which - 1
        if ctx.speak then ctx.speak("سورۃ نمبر " .. tostring(selectedSurahNo) .. " کی آیات لوڈ ہو رہی ہیں") end
        openSurahAyahList(selectedSurahNo)
      end
    end,
    "مائیک تلاش / Voice Search",
    function() startVoiceSearch() end,
    nil,
    nil
  )
end

-- ایک سے زیادہ آیات منتخب کر کے کاپی اور شیئر کرنے کا ڈائیلاگ
function showMultiCopyDialog(ayahItemsData, surahNameAr, surahNameEn, surahNo, preselectedAyahNo, includeEnglishByDefault)
  runOnMainThread(function()
    pcall(function()
      local oldDialog = activeMainDialog
      local scroll = ScrollView(ctx)
      local layout = LinearLayout(ctx)
      layout.setOrientation(LinearLayout.VERTICAL)
      layout.setPadding(40, 40, 40, 40)

      local dialogRef = nil
      local checkBoxes = {}
      local includeEnglish = includeEnglishByDefault or false

      local topActionRow = LinearLayout(ctx)
      topActionRow.setOrientation(LinearLayout.HORIZONTAL)

      local closeTopBtn = Button(ctx)
      closeTopBtn.setText("بند کریں / Close")
      closeTopBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          safeDismissDialog(dialogRef)
          if activeMainDialog == dialogRef then activeMainDialog = nil end
        end
      })
      topActionRow.addView(closeTopBtn)

      local selectAllBtn = Button(ctx)
      selectAllBtn.setText("سب منتخب کریں / Select All")
      selectAllBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          for _, cb in ipairs(checkBoxes) do cb.setChecked(true) end
          if ctx.speak then ctx.speak("تمام آیات منتخب کر لی گئی ہیں") end
        end
      })
      topActionRow.addView(selectAllBtn)

      local clearAllBtn = Button(ctx)
      clearAllBtn.setText("سب ختم کریں / Clear")
      clearAllBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          for _, cb in ipairs(checkBoxes) do cb.setChecked(false) end
          if ctx.speak then ctx.speak("تمام انتخاب ختم کر دیا گیا ہے") end
        end
      })
      topActionRow.addView(clearAllBtn)
      layout.addView(topActionRow)

      local enToggleCb = CheckBox(ctx)
      enToggleCb.setText("انگلش ترجمہ بھی شامل کریں / Include English Translation")
      enToggleCb.setChecked(includeEnglish)
      enToggleCb.setPadding(0, 15, 0, 15)
      layout.addView(enToggleCb)

      local function buildSelectedAyahsText()
        local selectedCount, selectedNumbers, arList, urList, enList = 0, {}, {}, {}, {}
        for i, cb in ipairs(checkBoxes) do
          if cb.isChecked() then
            local item = ayahItemsData[i]
            selectedCount = selectedCount + 1
            table.insert(selectedNumbers, tostring(item.ayah_no))
            table.insert(arList, "(" .. tostring(item.ayah_no) .. ") " .. item.arabic)
            table.insert(urList, "(" .. tostring(item.ayah_no) .. ") " .. item.urdu)
            table.insert(enList, "(" .. tostring(item.ayah_no) .. ") " .. item.english)
          end
        end
        if selectedCount == 0 then return nil, 0 end
        local header = string.format("%s (%s)\nسورۃ نمبر: %d | منتخب آیات: %s\n\n", surahNameAr, surahNameEn, surahNo, table.concat(selectedNumbers, ", "))
        local finalText = header .. "عربی متن:\n" .. table.concat(arList, "\n") .. "\n\nاردو ترجمہ:\n" .. table.concat(urList, "\n")
        if enToggleCb.isChecked() then
          finalText = finalText .. "\n\nEnglish Translation:\n" .. table.concat(enList, "\n")
        end
        return finalText, selectedCount
      end

      local copyShareRow = LinearLayout(ctx)
      copyShareRow.setOrientation(LinearLayout.HORIZONTAL)
      copyShareRow.setPadding(0, 10, 0, 20)

      local copySelectedBtn = Button(ctx)
      copySelectedBtn.setText("منتخب آیات کاپی کریں / Copy Selected")
      copySelectedBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          local combinedText, count = buildSelectedAyahsText()
          if combinedText == nil then
            if ctx.speak then ctx.speak("براہِ کرم کم از کم ایک آیت منتخب کریں") end
            return
          end
          local clipboard = ctx.getSystemService(Context.CLIPBOARD_SERVICE)
          clipboard.setPrimaryClip(ClipData.newPlainText("Selected Ayahs", combinedText))
          if ctx.speak then ctx.speak(tostring(count) .. " آیات کاپی کر لی گئی ہیں") end
        end
      })
      copyShareRow.addView(copySelectedBtn)

      local shareSelectedBtn = Button(ctx)
      shareSelectedBtn.setText("منتخب آیات شیئر کریں / Share Selected")
      shareSelectedBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          local combinedText, count = buildSelectedAyahsText()
          if combinedText == nil then
            if ctx.speak then ctx.speak("براہِ کرم کم از کم ایک آیت منتخب کریں") end
            return
          end
          local sendIntent = Intent(Intent.ACTION_SEND)
          sendIntent.putExtra(Intent.EXTRA_TEXT, combinedText)
          sendIntent.setType("text/plain")
          local chooser = Intent.createChooser(sendIntent, "منتخب آیات شیئر کریں")
          openShareSheetCleanly(chooser)
        end
      })
      copyShareRow.addView(shareSelectedBtn)
      layout.addView(copyShareRow)

      for i, item in ipairs(ayahItemsData) do
        local cb = CheckBox(ctx)
        cb.setText("(" .. tostring(item.ayah_no) .. ") " .. item.arabic)
        pcall(function() cb.setTextLocale(Locale("ar", "SA")) end)
        cb.setTextSize(16)
        cb.setPadding(10, 18, 10, 18)
        if preselectedAyahNo ~= nil and item.ayah_no == preselectedAyahNo then cb.setChecked(true) end
        table.insert(checkBoxes, cb)
        layout.addView(cb)
      end

      scroll.addView(layout)

      dialogRef = AlertDialog.Builder(ctx, android.R.style.Theme_DeviceDefault_Dialog_Alert)
        .setTitle(surahNameAr .. " - آیات منتخب کریں")
        .setView(scroll)
        .setPositiveButton("بند کریں / Close", DialogInterface.OnClickListener{
          onClick = function() if activeMainDialog == dialogRef then activeMainDialog = nil end end
        })
        .create()

      dialogRef.getWindow().setType(WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY)
      dialogRef.show()
      activeMainDialog = dialogRef

      if oldDialog ~= nil and oldDialog ~= dialogRef then
        mainHandler.postDelayed(Runnable{ run = function() safeDismissDialog(oldDialog) end }, 120)
      end
    end)
  end)
end

-- منتخب کردہ سورت کی تمام آیات کی فہرست دکھانے کا فنکشن
function openSurahAyahList(surahNo, openMultiCopyDirectly, preselectedAyahNo, includeEnglishByDefault)
  local thread = Thread(Runnable{
    run = function()
      local ok, err = pcall(function()
        local surahUrl = "https://api.alquran.cloud/v1/surah/" .. tostring(surahNo) .. "/editions/quran-uthmani,ur.jalandhry,en.sahih"
        local res = fetchUrl(surahUrl, true)
        local json = JSONObject(res)
        if json.optInt("code", 0) ~= 200 then
          showErrorDialog("سورۃ نہیں ملی / Not Found", "سورۃ نمبر " .. tostring(surahNo) .. " لوڈ نہیں ہو سکی۔")
          return
        end

        local editions = json.getJSONArray("data")
        local arEd, urEd, enEd = editions.getJSONObject(0), editions.getJSONObject(1), editions.getJSONObject(2)
        local surahNameAr, surahNameEn, totalAyahs = arEd.getString("name"), arEd.getString("englishName"), arEd.getInt("numberOfAyahs")
        local arAyahs, urAyahs, enAyahs = arEd.getJSONArray("ayahs"), urEd.getJSONArray("ayahs"), enEd.getJSONArray("ayahs")

        local ayahMenuStrings, ayahItemsData, arParts, urParts, enParts = {}, {}, {}, {}, {}
        table.insert(ayahMenuStrings, "مکمل سورت ایک ساتھ دیکھیں / Full Surah (" .. tostring(totalAyahs) .. ")")

        for i = 0, arAyahs.length() - 1 do
          local arObj = arAyahs.getJSONObject(i)
          local aNo, gNo, jNo, rNo = arObj.getInt("numberInSurah"), arObj.getInt("number"), arObj.getInt("juz"), arObj.getInt("ruku")
          local aTxt, uTxt, eTxt = arObj.getString("text"), urAyahs.getJSONObject(i).getString("text"), enAyahs.getJSONObject(i).getString("text")

          table.insert(ayahMenuStrings, "(" .. tostring(aNo) .. ") " .. aTxt)
          table.insert(ayahItemsData, {
            global_ayah_no = gNo, surah_ar = surahNameAr, surah_en = surahNameEn, surah_no = surahNo,
            ayah_no = aNo, is_full_surah = false, juz_no = jNo, ruku_no = rNo,
            arabic = aTxt, urdu = uTxt, english = eTxt
          })
          table.insert(arParts, "(" .. tostring(aNo) .. ") " .. aTxt)
          table.insert(urParts, "(" .. tostring(aNo) .. ") " .. uTxt)
          table.insert(enParts, "(" .. tostring(aNo) .. ") " .. eTxt)
        end

        if openMultiCopyDirectly then
          showMultiCopyDialog(ayahItemsData, surahNameAr, surahNameEn, surahNo, preselectedAyahNo, includeEnglishByDefault)
          return
        end

        local fullSurahItem = {
          global_ayah_no = ayahItemsData[1].global_ayah_no, surah_ar = surahNameAr, surah_en = surahNameEn,
          surah_no = surahNo, ayah_no = 1, total_ayahs = totalAyahs, is_full_surah = true,
          juz_no = ayahItemsData[1].juz_no, ruku_no = ayahItemsData[1].ruku_no,
          arabic = table.concat(arParts, "\n"), urdu = table.concat(urParts, "\n"), english = table.concat(enParts, "\n")
        }

        showCleanListDialog(
          surahNameAr .. " (" .. surahNameEn .. ")",
          ayahMenuStrings,
          function(which)
            if which == 0 then
              showResultDialog(fullSurahItem, surahNo)
            else
              local chosenAyah = ayahItemsData[which]
              if chosenAyah ~= nil then showResultDialog(chosenAyah, surahNo) end
            end
          end,
          "سورتوں کی فہرست / Surah List",
          function() showSurahListDialog() end,
          "متعدد آیات کاپی کریں / Copy Multiple",
          function() showMultiCopyDialog(ayahItemsData, surahNameAr, surahNameEn, surahNo, nil, false) end
        )
      end)
      if not ok then showErrorDialog("تکنیکی خرابی / Technical Error", tostring(err)) end
    end
  })
  thread.start()
end

function showErrorDialog(errorTitle, errorDetails)
  runOnMainThread(function()
    pcall(function()
      local oldDialog = activeMainDialog
      local scroll = ScrollView(ctx)
      local layout = LinearLayout(ctx)
      layout.setOrientation(LinearLayout.VERTICAL)
      layout.setPadding(40, 40, 40, 40)
      local dialogRef = nil

      local topCloseBtn = Button(ctx)
      topCloseBtn.setText("بند کریں / Close")
      topCloseBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          stopCurrentAudio()
          safeDismissDialog(dialogRef)
          if activeMainDialog == dialogRef then activeMainDialog = nil end
        end
      })
      layout.addView(topCloseBtn)

      local topMicBtn = Button(ctx)
      topMicBtn.setText("نئی آیت تلاش کریں / Search New Ayah")
      topMicBtn.setOnClickListener(View.OnClickListener{
        onClick = function() stopCurrentAudio() startVoiceSearch() end
      })
      layout.addView(topMicBtn)

      local surahListBtn = Button(ctx)
      surahListBtn.setText("مرکزی فہرست کھولیں / Open Main List")
      surahListBtn.setOnClickListener(View.OnClickListener{
        onClick = function() stopCurrentAudio() showSurahListDialog() end
      })
      layout.addView(surahListBtn)

      local tv = TextView(ctx)
      tv.setText(tostring(errorDetails))
      tv.setTextSize(16)
      tv.setPadding(0, 20, 0, 20)
      tv.setTextIsSelectable(true)
      layout.addView(tv)

      local copyBtn = Button(ctx)
      copyBtn.setText("ایرر کاپی کریں / Copy Error")
      copyBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          local clipboard = ctx.getSystemService(Context.CLIPBOARD_SERVICE)
          clipboard.setPrimaryClip(ClipData.newPlainText("Lua Error", tostring(errorDetails)))
          if ctx.speak then ctx.speak("ایرر کاپی ہو گیا ہے") end
        end
      })
      layout.addView(copyBtn)

      scroll.addView(layout)
      dialogRef = AlertDialog.Builder(ctx, android.R.style.Theme_DeviceDefault_Dialog_Alert)
        .setTitle(tostring(errorTitle))
        .setView(scroll)
        .setPositiveButton("بند کریں / Close", DialogInterface.OnClickListener{
          onClick = function() if activeMainDialog == dialogRef then activeMainDialog = nil end end
        })
        .create()
      dialogRef.getWindow().setType(WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY)
      dialogRef.show()
      activeMainDialog = dialogRef

      if oldDialog ~= nil and oldDialog ~= dialogRef then
        mainHandler.postDelayed(Runnable{ run = function() safeDismissDialog(oldDialog) end }, 120)
      end
    end)
  end)
end

function fetchUrl(urlString, allowNotFound)
  local url = URL(urlString)
  local conn = url.openConnection()
  conn.setRequestMethod("GET")
  conn.setRequestProperty("User-Agent", "Mozilla/5.0")
  conn.setConnectTimeout(15000)
  conn.setReadTimeout(15000)

  local responseCode = conn.getResponseCode()
  local stream = (responseCode >= 200 and responseCode < 300) and conn.getInputStream() or conn.getErrorStream()
  if stream == nil then
    if allowNotFound and responseCode == 404 then return '{"code":404,"status":"NOT FOUND","data":{"count":0}}' end
    error("HTTP Error " .. tostring(responseCode))
  end

  local reader = BufferedReader(InputStreamReader(stream, "UTF-8"))
  local sb = StringBuilder()
  local line = reader.readLine()
  while line ~= nil do
    sb.append(line)
    line = reader.readLine()
  end
  reader.close()

  local body = sb.toString()
  if allowNotFound and responseCode == 404 then return body end
  if responseCode < 200 or responseCode >= 300 then error("HTTP Error " .. tostring(responseCode) .. ": " .. body) end
  return body
end

function downloadAudioStreamToOutput(urlString, outStream)
  local url = URL(urlString)
  local conn = url.openConnection()
  conn.setRequestMethod("GET")
  conn.setRequestProperty("User-Agent", "Mozilla/5.0")
  conn.setInstanceFollowRedirects(true)
  conn.setConnectTimeout(20000)
  conn.setReadTimeout(20000)

  local code = conn.getResponseCode()
  if code < 200 or code >= 300 then error("آڈیو ڈاؤن لوڈ ناکام (HTTP " .. tostring(code) .. ")") end

  local inStream = BufferedInputStream(conn.getInputStream())
  local buf = byte[8192]
  local n = inStream.read(buf)
  while n ~= -1 do
    outStream.write(buf, 0, n)
    n = inStream.read(buf)
  end
  inStream.close()
end

function createAudioFileUri(item, editionId, withTranslation, transAudioEdition)
  local arUrl = fetchEditionAudioUrl(item.global_ayah_no, editionId)
  local trUrl = nil
  if withTranslation then pcall(function() trUrl = fetchEditionAudioUrl(item.global_ayah_no, transAudioEdition) end) end

  local modeTag = withTranslation and "WithTrans" or "NoTrans"
  local safeName = string.format("Surah_%d_Ayah_%d_%s_%d.mp3", item.surah_no, item.ayah_no, modeTag, os.time())

  if Build.VERSION.SDK_INT >= 29 then
    local resolver = ctx.getContentResolver()
    local values = ContentValues()
    values.put(MediaStore.MediaColumns.DISPLAY_NAME, safeName)
    values.put(MediaStore.MediaColumns.MIME_TYPE, "audio/mpeg")
    values.put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_MUSIC .. "/QuranAyat")

    local uri = resolver.insert(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, values)
    if uri == nil then error("میڈیا اسٹوریج میں فائل بنانے میں ناکامی") end
    local outStream = resolver.openOutputStream(uri)
    if outStream == nil then error("آڈیو فائل لکھنے کی اجازت نہیں ملی") end

    downloadAudioStreamToOutput(arUrl, outStream)
    if withTranslation and trUrl ~= nil and trUrl ~= "" then downloadAudioStreamToOutput(trUrl, outStream) end
    outStream.flush()
    outStream.close()
    return uri, safeName
  else
    pcall(function() StrictMode.setVmPolicy(StrictMode.VmPolicy.Builder().build()) end)
    local dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC), "QuranAyat")
    if not dir.exists() then dir.mkdirs() end
    local outFile = File(dir, safeName)
    local outStream = FileOutputStream(outFile)

    downloadAudioStreamToOutput(arUrl, outStream)
    if withTranslation and trUrl ~= nil and trUrl ~= "" then downloadAudioStreamToOutput(trUrl, outStream) end
    outStream.flush()
    outStream.close()
    return Uri.fromFile(outFile), outFile.getAbsolutePath()
  end
end

function encodePathSegment(text)
  return URLEncoder.encode(text, "UTF-8"):gsub("%+", "%%20")
end

function cleanArabicForApi(text)
  if text == nil then return "" end
  local s = tostring(text)
  local diacritics = {"ً","ٌ","ٍ","َ","ُ","ِ","ّ","ْ","ٓ","ٔ","ٕ","ٰ","ۖ","ۗ","ۘ","ۙ","ۚ","ۛ","ۜ","۟","۠","ۡ","ۢ","ۣ","ۤ","ۥ","ۦ","ۧ","ۨ","۩","۪","۫","۬","ۭ","ـ"}
  for _, mark in ipairs(diacritics) do s = s:gsub(mark, "") end
  s = s:gsub("أ","ا"):gsub("إ","ا"):gsub("آ","ا"):gsub("ٱ","ا"):gsub("ى","ي"):gsub("ؤ","و"):gsub("ئ","ي")
  return s:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
end

local SURAH_LIST = {
  {1,{"فاتحه","الفاتحه","الحمد","fatiha","fatihah"}},{2,{"بقره","البقره","baqarah","baqara"}},{3,{"ال عمران","عمران","imran","al imran"}},{4,{"نساء","النساء","nisa","nisaa"}},{5,{"مائده","المائده","maidah","maida"}},
  {6,{"انعام","الانعام","anam","anaam"}},{7,{"اعراف","الاعراف","araf","aaraf"}},{8,{"انفال","الانفال","anfal"}},{9,{"توبه","التوبه","براءه","tawbah","taubah","toba"}},{10,{"يونس","yunus","younus"}},
  {11,{"هود","hud","hood"}},{12,{"يوسف","yusuf","yousuf"}},{13,{"رعد","الرعد","rad","raad"}},{14,{"ابراهيم","ibrahim"}},{15,{"حجر","الحجر","hijr"}},
  {16,{"نحل","النحل","nahl"}},{17,{"اسراء","الاسراء","بني اسرائيل","isra","bani israel"}},{18,{"كهف","الكهف","kahf","kahaf"}},{19,{"مريم","maryam","mariam"}},{20,{"طه","طاها","taha"}},
  {21,{"انبياء","الانبياء","anbiya","ambiya"}},{22,{"حج","الحج","hajj"}},{23,{"مومنون","المومنون","muminun","mominoon"}},{24,{"نور","النور","nur","noor"}},{25,{"فرقان","الفرقان","furqan"}},
  {26,{"شعراء","الشعراء","shuara"}},{27,{"نمل","النمل","naml"}},{28,{"قصص","القصص","qasas"}},{29,{"عنكبوت","العنكبوت","ankabut"}},{30,{"روم","الروم","rum","room"}},
  {31,{"لقمان","luqman"}},{32,{"سجده","السجده","sajdah","sajda"}},{33,{"احزاب","الاحزاب","ahzab"}},{34,{"سبا","saba"}},{35,{"فاطر","fatir"}},
  {36,{"يس","ياسين","yaseen","yasin"}},{37,{"صافات","الصافات","saffat"}},{38,{"ص","صاد","sad","saad"}},{39,{"زمر","الزمر","zumar"}},{40,{"غافر","مومن","المومن","ghafir","mumin"}},
  {41,{"فصلت","حم سجده","fussilat"}},{42,{"شوري","الشوري","shura"}},{43,{"زخرف","الزخرف","zukhruf"}},{44,{"دخان","الدخان","dukhan"}},{45,{"جاثيه","الجاثيه","jathiyah","jasiya"}},
  {46,{"احقاف","الاحقاف","ahqaf"}},{47,{"محمد","muhammad","mohammad"}},{48,{"فتح","الفتح","fath","fatah"}},{49,{"حجرات","الحجرات","hujurat"}},{50,{"ق","قاف","qaf"}},
  {51,{"ذاريات","الذاريات","dhariyat","zariyat"}},{52,{"طور","الطور","tur","toor"}},{53,{"نجم","النجم","najm"}},{54,{"قمر","القمر","qamar"}},{55,{"رحمن","الرحمن","رحمان","rahman"}},
  {56,{"واقعه","الواقعه","waqiah","waqia"}},{57,{"حديد","الحديد","hadid"}},{58,{"مجادله","المجادله","mujadila","mujadilah"}},{59,{"حشر","الحشر","hashr"}},{60,{"ممتحنه","الممتحنه","mumtahanah","mumtahina"}},
  {61,{"صف","الصف","saff"}},{62,{"جمعه","الجمعه","jumuah","juma"}},{63,{"منافقون","المنافقون","munafiqun"}},{64,{"تغابن","التغابن","taghabun"}},{65,{"طلاق","الطلاق","talaq"}},
  {66,{"تحريم","التحريم","tahrim"}},{67,{"ملك","الملك","تبارك","mulk"}},{68,{"قلم","القلم","qalam"}},{69,{"حاقه","الحاقه","haqqah"}},{70,{"معارج","المعارج","maarij"}},
  {71,{"نوح","nuh","nooh"}},{72,{"جن","الجن","jinn"}},{73,{"مزمل","المزمل","muzzammil","muzammil"}},{74,{"مدثر","المدثر","muddaththir","mudassir"}},{75,{"قيامه","القيامه","qiyamah","qiyama"}},
  {76,{"انسان","الانسان","دهر","الدهر","insan","dahr"}},{77,{"مرسلات","المرسلات","mursalat"}},{78,{"نبا","النبا","عم","naba"}},{79,{"نازعات","النازعات","naziat"}},{80,{"عبس","abasa"}},
  {81,{"تكوير","التكوير","takwir"}},{82,{"انفطار","الانفطار","infitar"}},{83,{"مطففين","المطففين","mutaffifin"}},{84,{"انشقاق","الانشقاق","inshiqaq"}},{85,{"بروج","البروج","buruj"}},
  {86,{"طارق","الطارق","tariq"}},{87,{"اعلي","الاعلي","ala"}},{88,{"غاشيه","الغاشيه","ghashiyah"}},{89,{"فجر","الفجر","fajr"}},{90,{"بلد","البلد","balad"}},
  {91,{"شمس","الشمس","shams"}},{92,{"ليل","الليل","layl","lail"}},{93,{"ضحي","الضحي","duha"}},{94,{"شرح","الشرح","انشراح","الم نشرح","sharh","inshirah"}},{95,{"تين","التين","tin","teen"}},
  {96,{"علق","العلق","اقرا","alaq"}},{97,{"قدر","القدر","qadr","qadar"}},{98,{"بينه","البينه","bayyinah","bayyina"}},{99,{"زلزله","الزلزله","zalzalah","zilzal"}},{100,{"عاديات","العاديات","adiyat"}},
  {101,{"قارعه","القارعه","qariah","qaria"}},{102,{"تكاثر","التكاثر","takathur","takasur"}},{103,{"عصر","العصر","asr"}},{104,{"همزه","الهمزه","humazah"}},{105,{"فيل","الفيل","fil","feel"}},
  {106,{"قريش","quraysh","quraish"}},{107,{"ماعون","الماعون","maun"}},{108,{"كوثر","الكوثر","kawthar","kausar"}},{109,{"كافرون","الكافرون","kafirun","kafiroon"}},{110,{"نصر","النصر","nasr"}},
  {111,{"مسد","المسد","لهب","masad","lahab"}},{112,{"اخلاص","الاخلاص","قل هو الله احد","ikhlas"}},{113,{"فلق","الفلق","falaq"}},{114,{"ناس","الناس","nas","naas"}}
}

function normalizeNumbersInText(text)
  local s = text:lower()
  local digitMap = {["٠"]="0",["١"]="1",["٢"]="2",["٣"]="3",["٤"]="4",["٥"]="5",["٦"]="6",["٧"]="7",["٨"]="8",["٩"]="9",["۰"]="0",["۱"]="1",["۲"]="2",["۳"]="3",["۴"]="4",["۵"]="5",["۶"]="6",["۷"]="7",["۸"]="8",["۹"]="9"}
  for k, v in pairs(digitMap) do s = s:gsub(k, v) end
  local wordNumbers = {{"thirty","30"},{"twenty","20"},{"nineteen","19"},{"eighteen","18"},{"seventeen","17"},{"sixteen","16"},{"fifteen","15"},{"fourteen","14"},{"thirteen","13"},{"twelve","12"},{"eleven","11"},{"ten","10"},{"nine","9"},{"eight","8"},{"seven","7"},{"six","6"},{"five","5"},{"four","4"},{"three","3"},{"two","2"},{"one","1"},{"first","1"},{"second","2"},{"third","3"},{"fourth","4"},{"fifth","5"},{"بيس","20"},{"عشرين","20"},{"تيس","30"},{"ثلاثين","30"},{"واحد","1"},{"الاولي","1"},{"اولي","1"},{"ايك","1"},{"اثنين","2"},{"اثنان","2"},{"الثانيه","2"},{"دو","2"},{"ثلاثه","3"},{"ثلاث","3"},{"الثالثه","3"},{"تين","3"},{"اربعه","4"},{"اربع","4"},{"الرابعه","4"},{"چار","4"},{"خمسه","5"},{"خمس","5"},{"الخامسه","5"},{"پانچ","5"},{"سته","6"},{"ست","6"},{"السادسه","6"},{"چه","6"},{"سبعه","7"},{"سبع","7"},{"السابعه","7"},{"سات","7"},{"ثمانيه","8"},{"ثمان","8"},{"الثامنه","8"},{"اٹھ","8"},{"تسعه","9"},{"تسع","9"},{"التاسعه","9"},{"نو","9"},{"عشره","10"},{"عشر","10"},{"العاشره","10"},{"دس","10"}}
  for _, pair in ipairs(wordNumbers) do
    s = s:gsub("%f[%w]" .. pair[1] .. "%f[%W]", pair[2]):gsub(pair[1], " " .. pair[2] .. " ")
  end
  return s:gsub("%s+", " ")
end

function parseQuranVoiceReference(alternatives)
  for _, raw in ipairs(alternatives) do
    local baseNorm = cleanArabicForApi(raw):gsub("ة","ه"):gsub("ک","ك"):gsub("ی","ي"):gsub("ہ","ه"):gsub("ے","ي")
    local norm = normalizeNumbersInText(baseNorm)

    if norm:find("كلم", 1, true) or norm:find("kalim", 1, true) then return "kalimah_list", nil, nil, nil end
    if norm:find("دعا", 1, true) or norm:find("dua", 1, true) then return "dua_list", nil, nil, nil end

    local paraNoStr = norm:match("para%s*number%s*(%d+)") or norm:match("para%s*(%d+)") or norm:match("juz%s*number%s*(%d+)") or norm:match("juz%s*(%d+)") or norm:match("پاره%s*نمبر%s*(%d+)") or norm:match("پاره%s*(%d+)") or norm:match("جزء%s*(%d+)")
    local hasSurahKeyword = norm:find("surah",1,true) or norm:find("sura",1,true) or norm:find("سوره",1,true) or norm:find("صوره",1,true) or norm:find("سور",1,true) or norm:find("صور",1,true)
    local hasAyahKeyword = norm:find("ayat",1,true) or norm:find("ayah",1,true) or norm:find("verse",1,true) or norm:find("ايه",1,true) or norm:find("ايت",1,true) or norm:find("نمبر",1,true) or norm:find("number",1,true) or norm:find("رقم",1,true)

    local foundSurahNo = nil
    for _, entry in ipairs(SURAH_LIST) do
      local sNo = entry[1]
      for _, alias in ipairs(entry[2]) do
        local cleanAlias = alias:gsub("ة","ه"):lower()
        if norm:find(cleanAlias, 1, true) and (hasSurahKeyword or hasAyahKeyword or paraNoStr ~= nil or norm == cleanAlias) then
          foundSurahNo = sNo
          break
        end
      end
      if foundSurahNo ~= nil then break end
    end

    if foundSurahNo == nil and hasSurahKeyword then
      local sDigit = norm:match("surah%s*number%s*(%d+)") or norm:match("surah%s*(%d+)") or norm:match("sura%s*(%d+)") or norm:match("سوره%s*نمبر%s*(%d+)") or norm:match("صوره%s*نمبر%s*(%d+)") or norm:match("سوره%s*(%d+)") or norm:match("صوره%s*(%d+)") or norm:match("(%d+)")
      if sDigit ~= nil then
        local sn = tonumber(sDigit)
        if sn ~= nil and sn >= 1 and sn <= 114 then foundSurahNo = sn end
      end
    end

    local ayahNoStr = norm:match("ayat%s*number%s*(%d+)") or norm:match("ayat%s*(%d+)") or norm:match("ayah%s*number%s*(%d+)") or norm:match("ayah%s*(%d+)") or norm:match("verse%s*(%d+)") or norm:match("ايت%s*نمبر%s*(%d+)") or norm:match("ايت%s*(%d+)") or norm:match("ايه%s*نمبر%s*(%d+)") or norm:match("ايه%s*(%d+)") or norm:match("رقم%s*(%d+)")
    local ayahNo = ayahNoStr and tonumber(ayahNoStr) or nil

    if foundSurahNo ~= nil and ayahNo == nil then
      local nums = {}
      for d in norm:gmatch("(%d+)") do table.insert(nums, tonumber(d)) end
      if #nums > 0 and (nums[#nums] ~= foundSurahNo or #nums > 1) then ayahNo = nums[#nums] end
    end

    if foundSurahNo ~= nil then
      if ayahNo == nil then return "full_surah", foundSurahNo, nil, tonumber(paraNoStr)
      else return "surah_ayah", foundSurahNo, ayahNo, tonumber(paraNoStr) end
    elseif paraNoStr ~= nil then
      local pNo = tonumber(paraNoStr)
      if pNo ~= nil and pNo >= 1 and pNo <= 30 then return "juz", pNo, (ayahNo or 1), pNo end
    end
  end
  return nil, nil, nil, nil
end

function splitWords(text)
  local list = {}
  for w in text:gmatch("%S+") do table.insert(list, w) end
  return list
end

function pickBestMatch(matchesArray, targetCleanText)
  local len = matchesArray.length()
  if len == 0 then return nil end
  if len == 1 then return matchesArray.getJSONObject(0) end
  local targetWords = splitWords(targetCleanText)
  local bestObj, bestScore = matchesArray.getJSONObject(0), -1
  for i = 0, math.min(len - 1, 25) do
    local obj = matchesArray.getJSONObject(i)
    local matchText = cleanArabicForApi(obj.optString("text", ""))
    local score = (matchText == targetCleanText) and 100 or (matchText:find(targetCleanText, 1, true) and 50 or 0)
    for _, tw in ipairs(targetWords) do if matchText:find(tw, 1, true) then score = score + 10 end end
    score = score - math.floor(math.abs(#matchText - #targetCleanText) / 10)
    if score > bestScore then bestScore, bestObj = score, obj end
  end
  return bestObj
end

function tryQuranSearch(queryText, edition, fullTargetClean)
  if queryText == nil or queryText == "" then return nil end
  local searchUrl = "https://api.alquran.cloud/v1/search/" .. encodePathSegment(queryText) .. "/all/" .. edition
  local ok, json = pcall(function() return JSONObject(fetchUrl(searchUrl, true)) end)
  if ok and json ~= nil and json.optInt("code", 0) == 200 then
    local data = json.optJSONObject("data")
    if data ~= nil and data.optInt("count", 0) > 0 then return pickBestMatch(data.getJSONArray("matches"), fullTargetClean or queryText) end
  end
  return nil
end

function searchFromAlternatives(alternatives)
  local firstCleaned = ""
  for i = 1, #alternatives do
    local raw = alternatives[i]
    local cleaned = cleanArabicForApi(raw)
    if i == 1 then firstCleaned = cleaned end
    local match = tryQuranSearch(cleaned, "quran-simple-clean", cleaned)
    if match ~= nil then return match, raw, cleaned end
    local taaNorm = cleaned:gsub("ة","ه")
    if taaNorm ~= cleaned then
      match = tryQuranSearch(taaNorm, "quran-simple-clean", cleaned)
      if match ~= nil then return match, raw, cleaned end
    end
    match = tryQuranSearch(raw, "quran-simple", cleaned)
    if match ~= nil then return match, raw, cleaned end
    local words = splitWords(cleaned)
    if #words >= 4 then
      match = tryQuranSearch(table.concat({words[1], words[2], words[3]}, " "), "quran-simple-clean", cleaned)
      if match ~= nil then return match, raw, cleaned end
      match = tryQuranSearch(table.concat({words[#words-2], words[#words-1], words[#words]}, " "), "quran-simple-clean", cleaned)
      if match ~= nil then return match, raw, cleaned end
    end
  end
  return nil, alternatives[1] or "", firstCleaned
end

function fetchEditionAudioUrl(ayahGlobalNo, editionId)
  local json = JSONObject(fetchUrl("https://api.alquran.cloud/v1/ayah/" .. tostring(ayahGlobalNo) .. "/" .. editionId, false))
  local data = json.getJSONObject("data")
  local audioUrl = data.optString("audio", "")
  if audioUrl == "" then
    local secArray = data.optJSONArray("audioSecondary")
    if secArray ~= nil and secArray.length() > 0 then audioUrl = secArray.getString(0) end
  end
  if audioUrl == "" then error("آڈیو دستیاب نہیں ہے: " .. editionId) end
  return audioUrl
end

function playRecitationAudio(ayahGlobalNo, editionId, reciterUrduName, withTranslation, transAudioEdition, stopBtn, repeatBtn)
  stopCurrentAudio()
  isAudioStoppedByUser = false
  if repeatBtn ~= nil then repeatBtn.setVisibility(View.VISIBLE) end
  if ctx.speak then ctx.speak(reciterUrduName .. (withTranslation and " کی آواز میں تلاوت مع ترجمہ لوڈ ہو رہی ہے" or " کی آواز میں صرف تلاوت لوڈ ہو رہی ہے")) end

  Thread(Runnable{
    run = function()
      local ok, err = pcall(function()
        local arabicAudioUrl = fetchEditionAudioUrl(ayahGlobalNo, editionId)
        local transAudioUrl = nil
        if withTranslation then pcall(function() transAudioUrl = fetchEditionAudioUrl(ayahGlobalNo, transAudioEdition) end) end

        runOnMainThread(function()
          if isAudioStoppedByUser then return end
          local function playSingleUrl(urlToPlay, onFinishedCallback)
            if isAudioStoppedByUser or urlToPlay == nil or urlToPlay == "" then
              if onFinishedCallback then onFinishedCallback() end
              return
            end
            local pOk, pErr = pcall(function()
              if currentMediaPlayer ~= nil then
                pcall(function() if currentMediaPlayer.isPlaying() then currentMediaPlayer.stop() end currentMediaPlayer.reset() currentMediaPlayer.release() end)
                currentMediaPlayer = nil
              end
              local mp = MediaPlayer()
              mp.setAudioStreamType(AudioManager.STREAM_MUSIC)
              mp.setDataSource(urlToPlay)
              mp.setOnPreparedListener(MediaPlayer.OnPreparedListener{
                onPrepared = function(player)
                  if isAudioStoppedByUser then stopCurrentAudio() return end
                  player.start()
                  if stopBtn ~= nil then stopBtn.setVisibility(View.VISIBLE) end
                end
              })
              mp.setOnCompletionListener(MediaPlayer.OnCompletionListener{
                onCompletion = function(player)
                  pcall(function() player.reset() player.release() end)
                  currentMediaPlayer = nil
                  if onFinishedCallback ~= nil and not isAudioStoppedByUser then onFinishedCallback()
                  else if stopBtn ~= nil then stopBtn.setVisibility(View.GONE) end end
                end
              })
              mp.setOnErrorListener(MediaPlayer.OnErrorListener{
                onError = function()
                  stopCurrentAudio()
                  if stopBtn ~= nil then stopBtn.setVisibility(View.GONE) end
                  if ctx.speak then ctx.speak("آڈیو چلانے میں خرابی پیش آئی") end
                  return true
                end
              })
              currentMediaPlayer = mp
              mp.prepareAsync()
            end)
            if not pOk then showErrorDialog("آڈیو ایرر / Audio Error", tostring(pErr)) end
          end

          playSingleUrl(arabicAudioUrl, function()
            if withTranslation and transAudioUrl ~= nil and transAudioUrl ~= "" and not isAudioStoppedByUser then
              playSingleUrl(transAudioUrl, function() if stopBtn ~= nil then stopBtn.setVisibility(View.GONE) end end)
            else
              if stopBtn ~= nil then stopBtn.setVisibility(View.GONE) end
            end
          end)
        end)
      end)
      if not ok then showErrorDialog("آڈیو لوڈ ایرر / Audio Load Error", tostring(err)) end
    end
  }).start()
end

function searchFullQuranOnline(alternatives)
  Thread(Runnable{
    run = function()
      local ok, err = pcall(function()
        local refType, refMainNo, refAyahNo = parseQuranVoiceReference(alternatives)
        if refType == "kalimah_list" then showKalimahListDialog() return end
        if refType == "dua_list" then showDuaListDialog() return end
        if refType == "full_surah" and refMainNo ~= nil then openSurahAyahList(refMainNo) return end

        local detailUrl = nil
        if refType == "surah_ayah" and refMainNo ~= nil then
          detailUrl = "https://api.alquran.cloud/v1/ayah/" .. tostring(refMainNo) .. ":" .. tostring(refAyahNo) .. "/editions/quran-uthmani,ur.jalandhry,en.sahih"
        elseif refType == "juz" and refMainNo ~= nil then
          local jJson = JSONObject(fetchUrl("https://api.alquran.cloud/v1/juz/" .. tostring(refMainNo) .. "/quran-uthmani", true))
          if jJson.optInt("code", 0) == 200 then
            local ayahsArr = jJson.getJSONObject("data").getJSONArray("ayahs")
            local targetIdx = (refAyahNo or 1) - 1
            if targetIdx >= 0 and targetIdx < ayahsArr.length() then
              detailUrl = "https://api.alquran.cloud/v1/ayah/" .. tostring(ayahsArr.getJSONObject(targetIdx).getInt("number")) .. "/editions/quran-uthmani,ur.jalandhry,en.sahih"
            else
              showErrorDialog("آیت نہیں ملی / Not Found", "پارہ نمبر " .. tostring(refMainNo) .. " میں آیت نمبر " .. tostring(refAyahNo) .. " موجود نہیں ہے۔")
              return
            end
          end
        else
          local firstMatch = searchFromAlternatives(alternatives)
          if firstMatch ~= nil then
            detailUrl = "https://api.alquran.cloud/v1/ayah/" .. tostring(firstMatch.getInt("number")) .. "/editions/quran-uthmani,ur.jalandhry,en.sahih"
          else
            showSurahListDialog()
            return
          end
        end

        if detailUrl == nil then showSurahListDialog() return end
        local dJson = JSONObject(fetchUrl(detailUrl, true))
        if dJson.optInt("code", 0) ~= 200 then
          showErrorDialog("آیت نہیں ملی / Not Found", "مطلوبہ آیت نمبر موجود نہیں ہے۔")
          return
        end

        local editions = dJson.getJSONArray("data")
        local arObj = editions.getJSONObject(0)
        local surahObj = arObj.getJSONObject("surah")
        local surahNo = surahObj.getInt("number")

        runOnMainThread(function()
          showResultDialog({
            global_ayah_no = arObj.getInt("number"),
            surah_ar = surahObj.getString("name"),
            surah_en = surahObj.getString("englishName"),
            surah_no = surahNo,
            ayah_no = arObj.getInt("numberInSurah"),
            is_full_surah = false,
            juz_no = arObj.getInt("juz"),
            ruku_no = arObj.getInt("ruku"),
            arabic = arObj.getString("text"),
            urdu = editions.getJSONObject(1).getString("text"),
            english = editions.getJSONObject(2).getString("text")
          }, surahNo)
        end)
      end)
      if not ok then showErrorDialog("تکنیکی خرابی / Technical Error", tostring(err)) end
    end
  }).start()
end

function showResultDialog(item, currentSurahNoForBack)
  runOnMainThread(function()
    pcall(function()
      local oldDialog = activeMainDialog
      local urduShown = false
      local englishShown = false
      local withTranslationMode = true
      local selectedReciterName = "قاری عبدالباسط"
      local selectedEditionId = "ar.abdulbasitmurattal"
      local cachedAudioUri, cachedCacheKey, dialogRef = nil, nil, nil
      local backSurahNo = currentSurahNoForBack or item.surah_no

      local function getTransAudioEdition()
        return englishShown and "en.walk" or "ur.khan"
      end

      local headerInfo = item.is_full_surah and
        string.format("%s (%s)\nسورۃ نمبر: %d | کل آیات: %d | پارہ: %d\n\n", item.surah_ar, item.surah_en, item.surah_no, item.total_ayahs or 0, item.juz_no) or
        string.format("%s (%s)\nسورۃ نمبر: %d | آیت نمبر: %d | پارہ: %d | رکوع: %d\n\n", item.surah_ar, item.surah_en, item.surah_no, item.ayah_no, item.juz_no, item.ruku_no)

      local function buildFullCopyText()
        local txt = headerInfo .. "عربی متن:\n" .. item.arabic
        if urduShown then txt = txt .. "\n\nاردو ترجمہ:\n" .. item.urdu end
        if englishShown then txt = txt .. "\n\nEnglish Translation:\n" .. item.english end
        return txt
      end

      local scroll = ScrollView(ctx)
      local layout = LinearLayout(ctx)
      layout.setOrientation(LinearLayout.VERTICAL)
      layout.setPadding(40, 40, 40, 40)

      local topCloseBtn = Button(ctx)
      topCloseBtn.setText("بند کریں / Close")
      topCloseBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          stopCurrentAudio()
          safeDismissDialog(dialogRef)
          if activeMainDialog == dialogRef then activeMainDialog = nil end
        end
      })
      layout.addView(topCloseBtn)

      local topNavLayout = LinearLayout(ctx)
      topNavLayout.setOrientation(LinearLayout.HORIZONTAL)

      local topMicBtn = Button(ctx)
      topMicBtn.setText("نئی تلاش / Search")
      topMicBtn.setOnClickListener(View.OnClickListener{
        onClick = function() stopCurrentAudio() startVoiceSearch() end
      })
      topNavLayout.addView(topMicBtn)

      local topAyahListBtn = Button(ctx)
      topAyahListBtn.setText("اس سورت کی آیات / Ayah List")
      topAyahListBtn.setOnClickListener(View.OnClickListener{
        onClick = function() stopCurrentAudio() openSurahAyahList(backSurahNo) end
      })
      topNavLayout.addView(topAyahListBtn)

      local topSurahListBtn = Button(ctx)
      topSurahListBtn.setText("مرکزی فہرست / Main List")
      topSurahListBtn.setOnClickListener(View.OnClickListener{
        onClick = function() stopCurrentAudio() showSurahListDialog() end
      })
      topNavLayout.addView(topSurahListBtn)
      layout.addView(topNavLayout)

      local tv = TextView(ctx)
      tv.setText(item.arabic)
      pcall(function() tv.setTextLocale(Locale("ar", "SA")) end)
      tv.setTextSize(19)
      tv.setPadding(0, 20, 0, 0)
      tv.setTextIsSelectable(true)
      layout.addView(tv)

      local urTv = TextView(ctx)
      urTv.setText(item.urdu)
      pcall(function() urTv.setTextLocale(Locale("ur", "PK")) end)
      urTv.setTextSize(17)
      urTv.setPadding(0, 15, 0, 0)
      urTv.setTextIsSelectable(true)
      urTv.setVisibility(View.GONE)
      layout.addView(urTv)

      local enTv = TextView(ctx)
      enTv.setText(item.english)
      pcall(function() enTv.setTextLocale(Locale.US) end)
      enTv.setTextSize(16)
      enTv.setPadding(0, 15, 0, 0)
      enTv.setTextIsSelectable(true)
      enTv.setVisibility(View.GONE)
      layout.addView(enTv)

      local btnLayout1 = LinearLayout(ctx)
      btnLayout1.setOrientation(LinearLayout.HORIZONTAL)
      btnLayout1.setPadding(0, 25, 0, 0)

      local copyBtn = Button(ctx)
      copyBtn.setText("کاپی کریں / Copy")
      copyBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          local clipboard = ctx.getSystemService(Context.CLIPBOARD_SERVICE)
          clipboard.setPrimaryClip(ClipData.newPlainText("Quran Reference", buildFullCopyText()))
          if ctx.speak then ctx.speak("کاپی کر لیا گیا ہے") end
        end
      })
      btnLayout1.addView(copyBtn)

      local shareBtn = Button(ctx)
      shareBtn.setText("شیئر کریں / Share")
      shareBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          local sendIntent = Intent(Intent.ACTION_SEND)
          sendIntent.putExtra(Intent.EXTRA_TEXT, buildFullCopyText())
          sendIntent.setType("text/plain")
          local chooser = Intent.createChooser(sendIntent, "آیت شیئر کریں")
          openShareSheetCleanly(chooser)
        end
      })
      btnLayout1.addView(shareBtn)
      layout.addView(btnLayout1)

      local copyMultipleBtn = Button(ctx)
      copyMultipleBtn.setText("ایک سے زیادہ آیات کاپی کریں / Copy Multiple Ayahs")
      copyMultipleBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          if ctx.speak then ctx.speak("متعدد آیات منتخب کرنے کے لیے فہرست لوڈ ہو رہی ہے") end
          openSurahAyahList(item.surah_no, true, item.ayah_no, englishShown)
        end
      })
      layout.addView(copyMultipleBtn)

      local urSectionHeader = TextView(ctx)
      urSectionHeader.setText("اردو ترجمہ الگ سے:")
      urSectionHeader.setTextSize(16)
      urSectionHeader.setPadding(0, 25, 0, 8)
      layout.addView(urSectionHeader)

      local urBtnLayout = LinearLayout(ctx)
      urBtnLayout.setOrientation(LinearLayout.HORIZONTAL)

      local copyUrBtn = Button(ctx)
      copyUrBtn.setText("Copy Urdu")
      copyUrBtn.setVisibility(View.GONE)
      copyUrBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          local clipboard = ctx.getSystemService(Context.CLIPBOARD_SERVICE)
          local urOnly = string.format("%s (%s) - سورۃ %d، آیت %d\n\n%s", item.surah_ar, item.surah_en, item.surah_no, item.ayah_no, item.urdu)
          clipboard.setPrimaryClip(ClipData.newPlainText("Urdu Translation", urOnly))
          if ctx.speak then ctx.speak("اردو ترجمہ الگ کاپی ہو گیا ہے") end
        end
      })

      local urTranslateBtn = Button(ctx)
      urTranslateBtn.setText("اردو ترجمہ / Urdu Translation")
      urTranslateBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          if not urduShown then
            urduShown = true
            urTv.setVisibility(View.VISIBLE)
            urTranslateBtn.setText("اردو ترجمہ چھپائیں / Hide Urdu")
            copyUrBtn.setVisibility(View.VISIBLE)
          else
            urduShown = false
            urTv.setVisibility(View.GONE)
            urTranslateBtn.setText("اردو ترجمہ / Urdu Translation")
            copyUrBtn.setVisibility(View.GONE)
          end
        end
      })
      urBtnLayout.addView(urTranslateBtn)
      urBtnLayout.addView(copyUrBtn)
      layout.addView(urBtnLayout)

      local enSectionHeader = TextView(ctx)
      enSectionHeader.setText("انگلش ترجمہ الگ سے:")
      enSectionHeader.setTextSize(16)
      enSectionHeader.setPadding(0, 25, 0, 8)
      layout.addView(enSectionHeader)

      local enBtnLayout = LinearLayout(ctx)
      enBtnLayout.setOrientation(LinearLayout.HORIZONTAL)

      local copyEnBtn = Button(ctx)
      copyEnBtn.setText("Copy English")
      copyEnBtn.setVisibility(View.GONE)
      copyEnBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          local clipboard = ctx.getSystemService(Context.CLIPBOARD_SERVICE)
          local enOnly = string.format("%s (%s) - Surah %d, Ayah %d\n\n%s", item.surah_en, item.surah_ar, item.surah_no, item.ayah_no, item.english)
          clipboard.setPrimaryClip(ClipData.newPlainText("English Translation", enOnly))
          if ctx.speak then ctx.speak("انگلش ترجمہ الگ کاپی ہو گیا ہے") end
        end
      })

      local translateBtn = Button(ctx)
      translateBtn.setText("English Translation")
      translateBtn.setOnClickListener(View.OnClickListener{
        onClick = function()
          if not englishShown then
            englishShown = true
            enTv.setVisibility(View.VISIBLE)
            translateBtn.setText("Hide English")
            copyEnBtn.setVisibility(View.VISIBLE)
          else
            englishShown = false
            enTv.setVisibility(View.GONE)
            translateBtn.setText("English Translation")
            copyEnBtn.setVisibility(View.GONE)
          end
        end
      })
      enBtnLayout.addView(translateBtn)
      enBtnLayout.addView(copyEnBtn)
      layout.addView(enBtnLayout)

      local audioHeader = TextView(ctx)
      audioHeader.setText("آڈیو تلاوت موڈ اور قاری منتخب کریں:")
      audioHeader.setTextSize(16)
      audioHeader.setPadding(0, 25, 0, 10)
      layout.addView(audioHeader)

      local modeLayout = LinearLayout(ctx)
      modeLayout.setOrientation(LinearLayout.HORIZONTAL)
      modeLayout.setPadding(0, 0, 0, 10)

      local withTransBtn, withoutTransBtn = Button(ctx), Button(ctx)
      local function updateModeButtons()
        if withTranslationMode then
          withTransBtn.setText("With Translation (Active)")
          withoutTransBtn.setText("Without Translation")
        else
          withTransBtn.setText("With Translation")
          withoutTransBtn.setText("Without Translation (Active)")
        end
      end
      updateModeButtons()

      withTransBtn.setOnClickListener(View.OnClickListener{ onClick = function() withTranslationMode = true updateModeButtons() end })
      withoutTransBtn.setOnClickListener(View.OnClickListener{ onClick = function() withTranslationMode = false updateModeButtons() end })
      modeLayout.addView(withTransBtn)
      modeLayout.addView(withoutTransBtn)
      layout.addView(modeLayout)

      local stopAudioBtn = Button(ctx)
      stopAudioBtn.setText("تلاوت روکیں / Stop Audio")
      stopAudioBtn.setVisibility(View.GONE)
      stopAudioBtn.setOnClickListener(View.OnClickListener{ onClick = function() stopCurrentAudio() stopAudioBtn.setVisibility(View.GONE) end })

      local repeatAudioBtn = Button(ctx)
      repeatAudioBtn.setText("دوبارہ سنیں / Repeat")
      repeatAudioBtn.setOnClickListener(View.OnClickListener{
        onClick = function() playRecitationAudio(item.global_ayah_no, selectedEditionId, selectedReciterName, withTranslationMode, getTransAudioEdition(), stopAudioBtn, repeatAudioBtn) end
      })

      local btnAbdulBasit = Button(ctx)
      btnAbdulBasit.setText("قاری عبدالباسط")
      btnAbdulBasit.setOnClickListener(View.OnClickListener{
        onClick = function()
          selectedEditionId, selectedReciterName = "ar.abdulbasitmurattal", "قاری عبدالباسط"
          playRecitationAudio(item.global_ayah_no, selectedEditionId, selectedReciterName, withTranslationMode, getTransAudioEdition(), stopAudioBtn, repeatAudioBtn)
        end
      })
      layout.addView(btnAbdulBasit)

      local btnSudais = Button(ctx)
      btnSudais.setText("امام کعبہ شیخ سدیس")
      btnSudais.setOnClickListener(View.OnClickListener{
        onClick = function()
          selectedEditionId, selectedReciterName = "ar.abdurrahmaansudais", "امام کعبہ شیخ سدیس"
          playRecitationAudio(item.global_ayah_no, selectedEditionId, selectedReciterName, withTranslationMode, getTransAudioEdition(), stopAudioBtn, repeatAudioBtn)
        end
      })
      layout.addView(btnSudais)

      local btnAlafasy = Button(ctx)
      btnAlafasy.setText("راشد العفاسی")
      btnAlafasy.setOnClickListener(View.OnClickListener{
        onClick = function()
          selectedEditionId, selectedReciterName = "ar.alafasy", "راشد العفاسی"
          playRecitationAudio(item.global_ayah_no, selectedEditionId, selectedReciterName, withTranslationMode, getTransAudioEdition(), stopAudioBtn, repeatAudioBtn)
        end
      })
      layout.addView(btnAlafasy)

      local btnDawateIslami = Button(ctx)
      btnDawateIslami.setText("قاری دعوتِ اسلامی")
      btnDawateIslami.setOnClickListener(View.OnClickListener{
        onClick = function()
          selectedEditionId, selectedReciterName = "ar.husary", "قاری دعوتِ اسلامی"
          playRecitationAudio(item.global_ayah_no, selectedEditionId, selectedReciterName, withTranslationMode, getTransAudioEdition(), stopAudioBtn, repeatAudioBtn)
        end
      })
      layout.addView(btnDawateIslami)

      local playbackControlLayout = LinearLayout(ctx)
      playbackControlLayout.setOrientation(LinearLayout.HORIZONTAL)
      playbackControlLayout.setPadding(0, 10, 0, 0)
      playbackControlLayout.addView(repeatAudioBtn)
      playbackControlLayout.addView(stopAudioBtn)
      layout.addView(playbackControlLayout)

      local audioActionLayout = LinearLayout(ctx)
      audioActionLayout.setOrientation(LinearLayout.HORIZONTAL)
      audioActionLayout.setPadding(0, 15, 0, 0)

      local function processRealAudioFile(isShare)
        local currentEd, currentRec, currentWithTrans, currentTransEd = selectedEditionId, selectedReciterName, withTranslationMode, getTransAudioEdition()
        local cacheKey = currentEd .. "_" .. tostring(currentWithTrans) .. "_" .. currentTransEd
        local function executeAction(fileUri)
          if isShare then
            local sendIntent = Intent(Intent.ACTION_SEND)
            sendIntent.setType("audio/mpeg")
            sendIntent.putExtra(Intent.EXTRA_STREAM, fileUri)
            sendIntent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            local chooser = Intent.createChooser(sendIntent, "آڈیو فائل شیئر کریں")
            openShareSheetCleanly(chooser)
          else
            if ctx.speak then ctx.speak(currentRec .. " کی آڈیو فائل میوزک فولڈر میں محفوظ ہو گئی ہے") end
          end
        end
        if cachedAudioUri ~= nil and cachedCacheKey == cacheKey then executeAction(cachedAudioUri) return end
        if ctx.speak then ctx.speak(currentRec .. " کی آڈیو فائل تیار کی جا رہی ہے") end
        Thread(Runnable{
          run = function()
            local ok, uriRes = pcall(function() return createAudioFileUri(item, currentEd, currentWithTrans, currentTransEd) end)
            runOnMainThread(function()
              if ok and uriRes ~= nil then cachedAudioUri, cachedCacheKey = uriRes, cacheKey executeAction(uriRes)
              else showErrorDialog("آڈیو فائل ایرر", tostring(uriRes)) end
            end)
          end
        }).start()
      end

      local saveAudioBtn = Button(ctx)
      saveAudioBtn.setText("آڈیو محفوظ کریں / Save Audio")
      saveAudioBtn.setOnClickListener(View.OnClickListener{ onClick = function() processRealAudioFile(false) end })
      audioActionLayout.addView(saveAudioBtn)

      local shareAudioBtn = Button(ctx)
      shareAudioBtn.setText("آڈیو شیئر کریں / Share Audio")
      shareAudioBtn.setOnClickListener(View.OnClickListener{ onClick = function() processRealAudioFile(true) end })
      audioActionLayout.addView(shareAudioBtn)
      layout.addView(audioActionLayout)

      scroll.addView(layout)
      dialogRef = AlertDialog.Builder(ctx, android.R.style.Theme_DeviceDefault_Dialog_Alert)
        .setTitle(item.surah_ar .. " (" .. tostring(item.ayah_no) .. ")")
        .setView(scroll)
        .setNeutralButton("اس سورت کی آیات / Ayah List", DialogInterface.OnClickListener{ onClick = function() stopCurrentAudio() openSurahAyahList(backSurahNo) end })
        .setPositiveButton("بند کریں / Close", DialogInterface.OnClickListener{
          onClick = function()
            stopCurrentAudio()
            if activeMainDialog == dialogRef then activeMainDialog = nil end
          end
        })
        .create()
      dialogRef.setOnDismissListener(DialogInterface.OnDismissListener{
        onDismiss = function()
          stopCurrentAudio()
          if activeMainDialog == dialogRef then activeMainDialog = nil end
        end
      })
      dialogRef.getWindow().setType(WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY)
      dialogRef.show()
      activeMainDialog = dialogRef

      if oldDialog ~= nil and oldDialog ~= dialogRef then
        mainHandler.postDelayed(Runnable{ run = function() safeDismissDialog(oldDialog) end }, 120)
      end
    end)
  end)
end

function startVoiceSearch()
  runOnMainThread(function()
    local ok, err = pcall(function()
      if not SpeechRecognizer.isRecognitionAvailable(ctx) then
        showErrorDialog("مائیک ایرر / Mic Error", "Speech recognition service is not available.")
        return
      end
      local recognizer = SpeechRecognizer.createSpeechRecognizer(ctx)
      local intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
      intent.putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
      intent.putExtra(RecognizerIntent.EXTRA_LANGUAGE, "ar-SA")
      intent.putExtra("android.speech.extra.EXTRA_ADDITIONAL_LANGUAGES", {"en-US", "ur-PK"})
      intent.putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 5)
      intent.putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, false)

      recognizer.setRecognitionListener(RecognitionListener{
        onReadyForSpeech = function() end,
        onBeginningOfSpeech = function() end,
        onRmsChanged = function() end,
        onBufferReceived = function() end,
        onEndOfSpeech = function() end,
        onPartialResults = function() end,
        onEvent = function() end,
        onResults = function(results)
          local matches = results.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
          if matches ~= nil and matches.size() > 0 then
            local alternatives = {}
            for i = 0, matches.size() - 1 do table.insert(alternatives, matches.get(i)) end
            searchFullQuranOnline(alternatives)
          else
            showSurahListDialog()
          end
          pcall(function() recognizer.destroy() end)
        end,
        onError = function()
          pcall(function() recognizer.destroy() end)
          showSurahListDialog()
        end
      })
      recognizer.startListening(intent)
    end)
    if not ok then showErrorDialog("اسٹارٹ ایرر / Startup Error", tostring(err)) end
  end)
end

showSurahListDialog()