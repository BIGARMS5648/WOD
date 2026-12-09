-- Ashen Abyss: the story. Narration, what each quest giver says, and the bosses' words.
-- Every text is a { Korean, English } pair.
local ADDON, ns = ...

local S = {}
ns.STORY = S

-- Shown when a new hero starts.
S.intro = {
    { "태양이 꺼진 지 서른 해가 지났다. 하늘에는 재만 흩날리고, 세상은 긴 황혼 속에서 식어 갔다.",
      "Thirty years have passed since the sun went out. Ash drifts across the sky, and the world has been cooling in one long dusk." },
    { "사람들은 마지막 불씨를 등불에 나누어 담고, 그 불을 지키는 이들을 등불지기라 불렀다. 불씨가 약해질수록 어둠 속의 것들은 대담해졌다.",
      "People shared out the last embers into lanterns and named those who guarded them lantern-bearers. As the embers weakened, the things in the dark grew bold." },
    { "당신은 등불지기다. 전해 오는 말로는, 별 없는 봉우리 꼭대기에 세상의 첫 불꽃이 아직 잠들어 있다고 한다. 길은 소금 해안의 조류항에서 시작된다.",
      "You are a lantern-bearer. The old telling says the world's First Flame still sleeps atop the Starless Peak. The road begins at Tidehaven, on the Salt Coast." },
}

-- Shown on first arriving in each act's town. quest, vendor, smith, captain: who fills each role there
-- (keys of their look and of their lines in S.gossip).
S.acts = {
    { quest = "maren", vendor = "tobin", smith = "bram", captain = "sera",
      intro = { "조류항. 등대가 꺼진 뒤로 바다는 익사한 선원들을 뭍으로 돌려보내고 있다. 등대지기 마렌이 부두에서 당신의 등불을 알아본다.",
                "Tidehaven. Since the lighthouse went dark, the sea has been sending its drowned sailors back ashore. On the quay, Keeper Maren recognises your lantern." },
      idle = { "등대가 다시 켜질 때까지는 나도 잠들지 않을 걸세.", "I will not sleep until the lighthouse burns again." } },
    { quest = "ivar", vendor = "helga", smith = "ulf", captain = "bryn",
      intro = { "화롯골. 고원의 사람들은 화로 하나에 온 마을이 모여 겨울을 난다. 장로 이바르는 빙하 속에서 무언가 깨어났다고 말한다.",
                "Hearthhollow. The highlanders winter as one village around a single hearth. Elder Ivar says something has woken inside the glacier." },
      idle = { "화로 곁에 앉으시오. 고원에서는 불을 나누는 것이 인사요.", "Sit by the hearth. On the highlands, sharing fire is how we greet." } },
    { quest = "nell", vendor = "gurum", smith = "mor", captain = "luka",
      intro = { "포자 장터. 햇빛 없이 자라는 것은 버섯뿐이라, 사람들은 땅 밑으로 내려와 균사 사이에 장을 열었다. 그러나 숲은 더 이상 사람을 반기지 않는다.",
                "Spore Market. Only fungus grows without sunlight, so people came underground and set up market among the mycelium. But the forest no longer welcomes them." },
      idle = { "숨은 얕게 쉬어. 여기 공기에는 늘 뭔가 떠다니니까.", "Breathe shallow. There is always something drifting in the air down here." } },
    { quest = "oren", vendor = "tess", smith = "kara", captain = "hagen",
      intro = { "마지막 등불. 태양이 떨어진 땅의 가장자리에 등불지기들이 세운 최후의 야영지다. 재 속에서 군단이 일어나고, 일식의 군주가 태양의 주검 위에 앉아 있다.",
                "Last Lantern. The final camp the lantern-bearers raised at the edge of the land where the sun fell. A legion rises from the ash, and the Lord of the Eclipse sits upon the sun's corpse." },
      idle = { "등불을 내려놓지 마라, 형제여. 여기서는 꺼진 불이 가장 먼저 죽는다.", "Do not set your lantern down, sibling. Here, the unlit die first." } },
    { quest = "ilsa", vendor = "doran", smith = "vail", captain = "jorn",
      intro = { "별지기 야영지. 봉우리 위에는 별조차 없다. 별지기 일사는 서른 해 동안 빈 하늘을 지켜보며 누군가 불씨를 들고 오기를 기다렸다.",
                "Stargazers' Camp. Above the peak there are not even stars. For thirty years Stargazer Ilsa has watched the empty sky, waiting for someone to come carrying an ember." },
      idle = { "빈 하늘도 오래 보면 무늬가 보여요. 별이 있던 자리의 무늬요.", "Watch an empty sky long enough and you see a pattern. The pattern of where the stars were." } },
}

-- Townsfolk small talk: said over their heads when spoken to, and now and then to a passer-by.
S.gossip = {
    maren = {
        { "바다가 잔잔한 날이 더 무섭네. 그런 날엔 꼭 무언가 올라오거든.", "Calm seas frighten me more. Something always comes up on a calm day." },
        { "젊을 땐 등대 불빛으로 배를 셌지. 지금은 파도에 밀려오는 모자를 세네.", "When I was young I counted ships by the lighthouse beam. Now I count the hats the tide brings in." },
    },
    tobin = {
        { "양초 하나에 금화 한 닢. 비싸다고? 어둠은 공짜지만 그만한 값을 치르게 될걸.", "One gold a candle. Dear? Dark is free, but you pay for it all the same." },
        { "물에 젖은 물건은 안 받아. 익사자들 것일 수도 있으니까.", "I don't take anything wet. It might belong to the drowned." },
        { "두루마리는 넉넉히 사 둬. 바다 동굴에서 길을 잃으면 걸어서는 못 나와.", "Stock up on scrolls. Lose your way in the sea caves and you won't walk out." },
    },
    bram = {
        { "닻을 두드리던 망치로 칼날도 편다네. 쇠는 쇠니까.", "The hammer that beat anchors straightens blades too. Iron is iron." },
        { "소금기는 쇠를 먹어. 내구도가 바닥나기 전에 가져오게.", "Salt eats iron. Bring it in before it wears through." },
        { "깨진 날을 들고 싸우는 건 용기가 아니라 고집일세.", "Fighting with a broken edge isn't courage. It's stubbornness." },
    },
    sera = {
        { "내 경비대는 바다를 등지고 서는 법부터 배우지.", "My watch learns first to stand with their backs to the sea." },
        { "혼자 다니지 마. 한 명만 붙여도 등이 훨씬 든든해.", "Don't go alone. One blade at your back makes all the difference." },
        { "쓰러진 대원은 데려오기만 하면 다시 세워 주지. 값은 받지만.", "Bring back a fallen hand and I'll get them on their feet. For a price." },
    },
    ivar = {
        { "늙은이 말을 믿으시오. 고원의 눈은 소리 없이 사람을 삼키오.", "Trust an old man. Highland snow swallows people without a sound." },
        { "화로의 불이 푸르게 타는 밤이면 빙하가 우는 소리가 들리오.", "On nights the hearth burns blue, you can hear the glacier weep." },
    },
    helga = {
        { "늑대 가죽은 따뜻하지만, 늑대가 아직 안에 있을 땐 사지 마.", "Wolf pelts are warm. Just don't buy one with the wolf still in it." },
        { "털장화를 신어. 발가락은 고원에 두고 오기 쉬운 거야.", "Wear fur boots. Toes are an easy thing to leave behind up here." },
        { "금화는 얼지 않아. 그래서 난 금화가 좋아.", "Gold doesn't freeze. That's why I like it." },
    },
    ulf = {
        { "도끼는 나무를 패라고 만든 거요. 요즘은 다른 걸 패지만.", "Axes were made for chopping wood. These days they chop other things." },
        { "추위에 쇠가 잘 부러지오. 강화해 두면 덜하지.", "Cold makes iron brittle. Enhanced steel holds up better." },
        { "망치질 소리가 들리는 동안은 마을이 살아 있는 거요.", "As long as you hear the hammer, the village is alive." },
    },
    bryn = {
        { "내 사냥꾼들은 눈보라 속에서도 화살을 놓치지 않아.", "My hunters don't miss, not even in a blizzard." },
        { "늑대는 무리로 온다. 너도 무리를 지어 가.", "Wolves come in packs. Go in one yourself." },
        { "급료는 선불이다. 고원에선 내일을 장담 못 하니까.", "Pay up front. On the highlands, nobody promises tomorrow." },
    },
    nell = {
        { "버섯이 빛나는 쪽으로는 가지 마. 빛나는 건 대개 배가 고픈 거야.", "Don't walk toward glowing mushrooms. Things that glow are usually hungry." },
        { "이 장터의 절반은 포자를 팔고, 나머지 절반은 포자를 막는 걸 팔지.", "Half this market sells spores. The other half sells ways to keep them out." },
    },
    gurum = {
        { "두꺼비 기름 사 가. 아니면 두꺼비라도. 아니면... 그냥 물약이라도.", "Buy toad oil. Or a toad. Or... just a potion, then." },
        { "땅 밑에선 낮도 밤도 없어. 그래서 장사는 늘 열려 있지.", "Underground there's no day or night, so the shop never closes." },
        { "도박을 해 보겠나? 상자 속에 뭐가 들었는지 나도 몰라. 그게 재미지.", "Care to gamble? Even I don't know what's in the box. That's the fun." },
    },
    mor = {
        { "뿌리가 쇠를 감아 들어. 그래서 난 쇠에 뿌리를 감아 넣지.", "Roots wind into iron. So I wind iron into roots." },
        { "습기 때문에 날이 금방 무뎌져. 자주 들르게.", "The damp dulls an edge fast. Drop by often." },
        { "+5 넘게 강화한 칼은 균사도 피해 가더군.", "Past +5, even the mycelium steers clear of a blade." },
    },
    luka = {
        { "우리 용병단은 마스크를 벗지 않아. 너도 그러는 게 좋아.", "My company never takes off their masks. Neither should you." },
        { "숲에서 돌아온 놈들은 절반이야. 그래서 값이 두 배지.", "Half of them come back from the forest. That's why the price is double." },
        { "죽은 대원? 데려와. 포자가 먼저 데려가지만 않았다면 살려 낼 수 있어.", "A dead hand? Bring them. If the spores haven't taken them first, I can bring them round." },
    },
    oren = {
        { "등불 기름이 바닥나면 우리는 별을 태워야 할 거다. 별이 남아 있다면 말이지.", "When the lamp oil runs out we'll have to burn stars. If any are left." },
        { "재가 내리는 소리를 들어 봐라. 군단의 발소리와 똑같다.", "Listen to the ash falling. It sounds just like the legion marching." },
    },
    tess = {
        { "보급은 공평하게. 금화를 낸 사람에게 먼저.", "Supplies are shared fairly. Paying customers first." },
        { "물약 상자를 하나 열 때마다 누군가 살아 돌아오는 거야.", "Every crate of potions I open is someone coming back alive." },
        { "차원문 두루마리를 아끼지 마. 여기서 걸어서 돌아오는 사람은 없어.", "Don't skimp on portal scrolls. Nobody walks back from out there." },
    },
    kara = {
        { "태양이 떨어진 자리의 재로 담금질하면 쇠가 검게 변하지. 그리고 절대 부러지지 않아.", "Quench iron in the ash where the sun fell and it turns black. And it never breaks." },
        { "군단의 갑옷은 녹여서 쓴다. 놈들에게 돌려주는 셈이지.", "I melt down the legion's armor. Call it giving it back." },
        { "무형 장비는 내 망치로도 못 고쳐. 닳을 때까지 쓰고 버려.", "Ethereal gear is beyond even my hammer. Use it till it's gone." },
    },
    hagen = {
        { "백 명을 이끌고 왔다. 지금 남은 건 열둘이다.", "I came with a hundred. Twelve remain." },
        { "내 병사들은 오라를 두른 놈들부터 노리게 가르쳤다.", "I taught my soldiers to strike the ones wreathed in auras first." },
        { "쓰러진 자를 버리지 않는다. 그게 이 야영지의 유일한 규칙이다.", "We leave none of the fallen. It is the only rule of this camp." },
    },
    ilsa = {
        { "봉우리의 공기는 얇아서, 거짓말도 금방 숨이 차요.", "The air on the peak is thin. Even lies run out of breath." },
        { "별이 사라진 밤을 기억해요. 하나씩, 누가 불을 끄듯이.", "I remember the night the stars went. One by one, as if someone were snuffing them." },
    },
    doran = {
        { "고칠 수 없는 건 없어. 값이 있을 뿐이지. 아, 수리는 베일한테 가.", "Nothing can't be fixed. It just has a price. Oh, repairs are Vail's job." },
        { "이 톱니는 첫 불꽃이 꺼지기 전의 시계에서 나왔어.", "This cog came from a clock made before the First Flame went out." },
        { "물건이 좋으면 비싸. 비싸면 좋은 거고. 대체로는.", "Good things cost more. Costly things are good. Mostly." },
    },
    vail = {
        { "별쇠는 하늘에서 떨어진 별의 조각이지. 마지막 남은 별들이야.", "Starsteel is shards of fallen stars. The last of them." },
        { "정예 장비를 다루려면 그만한 힘이 있어야 해. 쇠가 사람을 고르거든.", "Elite gear needs the might to bear it. The steel chooses its wielder." },
        { "산꼭대기에선 쇠가 노래해. 강화할 때 귀 기울여 봐.", "On the summit, iron sings. Listen when it's being enhanced." },
    },
    jorn = {
        { "파수꾼은 잠들지 않는다. 그래서 돈을 많이 받지.", "Wardens don't sleep. That's why we cost so much." },
        { "봉우리에선 한 걸음 헛디디면 끝이다. 옆에 누군가 있어야 해.", "One misstep on the peak and you're done. Have someone beside you." },
        { "내 파수꾼들도 첫 불꽃을 보고 싶어 한다. 데려가 줘.", "My wardens want to see the First Flame too. Take them with you." },
    },
}

-- What the quest giver says when offering a quest and when it is handed in.
S.quests = {
    a1q1 = {
        offer = { "해변에 떠밀려 온 것들이 밤마다 마을 울타리를 긁어 대네. 등불을 든 사람이라면 저것들을 돌려보낼 수 있겠지. 난파선 해변부터 치워 주게.",
                  "What washes up on the shore scratches at our fences every night. One who carries a lantern can send them back. Start by clearing the Wreck Shore." },
        progress = { "아직 울타리 긁는 소리가 들리네. 난파선 해변은 마을 바로 아래, 썰물 때 드러나는 모래톱일세. 젖은 발자국을 따라가게.",
                     "I can still hear them at the fences. The Wreck Shore lies just below the village, the sandbar the ebb uncovers. Follow the wet footprints." },
        done = { "오늘 밤은 울타리가 조용하겠군. 고맙네, 등불지기.", "The fences will be quiet tonight. Thank you, lantern-bearer." } },
    a1q2 = {
        offer = { "등대의 렌즈가 사라졌네. 누군가 떼어 내 소금 습지에 감춰 두었지. 렌즈 없이는 불을 붙여도 바다까지 닿지 않네.",
                  "The lighthouse lens is gone. Someone pried it loose and hid it in the Salt Marsh. Without it, a flame will never reach the sea." },
        progress = { "렌즈는 습지 한가운데 어딘가의 상자 속일 걸세. 그 습지는 발밑을 믿을 수 없으니, 물이 고인 곳은 돌아서 가게.",
                     "The lens will be in a chest somewhere in the heart of the marsh. Nothing underfoot can be trusted there; go round the standing water." },
        done = { "금이 갔지만 쓸 만하겠군. 이제 불을 지킬 기름이 문제일세.", "Cracked, but it will serve. Now the trouble is oil to keep a flame." } },
    a1q3 = {
        offer = { "등대 기름은 갈고리손 바르도가 전부 쓸어 갔네. 밀수꾼 동굴에 쌓아 두고 어둠을 팔아 장사를 하지.",
                  "Hookhand Bardo carried off every drop of lamp oil. He hoards it in the Smugglers' Grotto and trades on the dark." },
        progress = { "바르도는 동굴 가장 안쪽, 기름통을 쌓아 둔 곳에 진을 치고 있을 걸세. 불을 함부로 휘두르지 말게. 그 동굴은 통째로 타오를 수 있어.",
                     "Bardo will be dug in at the very back of the grotto, among his oil casks. Mind where you swing that lantern. That cave could go up all at once." },
        done = { "바르도가 죽었다고? 놈이 죽기 전에 선장 이야기를 하지 않던가. 브라인... 그 이름을 다시 듣게 될 줄이야.",
                 "Bardo is dead? Did he speak of a captain before the end? Brine... I had hoped never to hear that name again." } },
    a1q4 = {
        offer = { "조수 웅덩이 동굴은 등대 지하로 이어지네. 물이 찰 때마다 익사자들이 그 길로 올라오지. 길을 틔워 주게.",
                  "The Tidepool Caverns run under the lighthouse. With every tide the drowned climb up that way. Open the road." },
        progress = { "물이 빠지는 동안에만 길이 열리네. 웅덩이에 비친 불빛이 흔들리면 그 밑에 뭔가 있는 걸세.",
                     "The way opens only while the water is out. If the light wavers in a pool, something lies beneath it." },
        done = { "이제 등대 아래로 내려갈 수 있겠군.", "Now the way beneath the lighthouse is open." } },
    a1q5 = {
        offer = { "하층을 떠도는 것은 코르빈일세. 브라인의 일등 항해사였지. 선장이 등대를 끄던 밤, 그가 문을 지켰어.",
                  "The one who haunts the depths is Corvin, Brine's first mate. The night the captain put out the light, he held the door." },
        progress = { "코르빈은 지금도 선장의 명령을 지키고 있네. 그를 원망하지는 말게. 충직함이 그를 거기 묶어 둔 거니까.",
                     "Corvin is still keeping his captain's order. Do not hate him for it. It is loyalty that holds him there." },
        done = { "코르빈이 쉬게 되었군. 남은 건 선장뿐이야.", "Corvin rests at last. Only the captain remains." } },
    a1q6 = {
        offer = { "브라인은 배를 암초로 끌어들이려고 제 손으로 등대를 껐네. 가라앉은 뒤에도 그 일을 계속하고 있지. 가서 끝내 주게.",
                  "Brine put out the lighthouse with his own hands to lure ships onto the rocks. Drowned, he is still at it. Go and end it." },
        progress = { "브라인은 등대 맨 밑, 바다가 들이치는 방에 있을 걸세. 그 자는 등불을 보면 꼭 끄려고 들 거야. 불을 꽉 쥐고 가게.",
                     "Brine will be at the very bottom of the lighthouse, in the room the sea pours into. He will try to put out any lantern he sees. Hold yours tight." },
        done = { "등대에 다시 불이 들어왔네! 서른 해 만일세. 그 불씨, 고원 너머까지 가져가게. 화롯골의 이바르가 길을 알 걸세.",
                 "The lighthouse burns again! Thirty years it has been. Carry that ember on, past the highlands. Ivar of Hearthhollow knows the road." } },

    a2q1 = {
        offer = { "늑대들이 굶주려 고개까지 내려왔소. 예전엔 불을 무서워했는데, 이제는 불빛을 보고 모여드오.",
                  "The wolves are starving and have come down to the pass. They used to fear fire. Now they gather to its light." },
        progress = { "늑대들은 무리 지어 다니오. 한 마리가 울면 나머지가 둘러싸러 오니, 등을 바위에 대고 싸우시오.",
                     "The wolves run in packs. When one howls the rest come to circle you. Fight with your back to the rock." },
        done = { "고개가 열렸으니 사냥꾼들이 다시 나갈 수 있겠소.", "With the pass open, our hunters can go out again." } },
    a2q2 = {
        offer = { "우리 화로의 불은 '꺼지지 않는 숯'에서 붙인 것이오. 원래 숯은 얼어붙은 호수 밑에 가라앉았소. 그것이 있어야 화로가 겨울을 넘기오.",
                  "Our hearth was lit from the Undying Coal. The coal itself sank beneath the Frozen Mere. Without it the hearth will not last the winter." },
        progress = { "호수 얼음은 두껍지만 숯이 가라앉은 자리만은 얼지 않소. 김이 피어오르는 곳을 찾으시오.",
                     "The ice on the mere is thick, but it never freezes where the coal went down. Look for the place where steam rises." },
        done = { "아직 따뜻하군... 서른 해를 얼음 밑에 있었는데도.", "Still warm... after thirty years under the ice." } },
    a2q3 = {
        offer = { "수정 광산의 광부들이 돌아오지 않소. 살아 돌아온 한 사람은 수정이 노래했다고, 그 노래에 여왕이 있다고 했소.",
                  "The miners of the Crystal Delve do not come back. The one who did said the crystals sang, and that the song had a queen." },
        progress = { "노랫소리가 들리면 귀를 막지 말고 따라가시오. 여왕은 노래 한가운데에 있소. 다만 너무 오래 듣지는 마시오.",
                     "If you hear singing, do not stop your ears; follow it. The queen is at the heart of the song. Only do not listen too long." },
        done = { "실리스의 노래가 그쳤구려. 광부들의 넋도 이제 내려오겠지.", "Silith's song has stopped. The miners' spirits can come down now." } },
    a2q4 = {
        offer = { "서리 동굴은 성채로 가는 뒷길이오. 그 안의 것들을 치우지 않으면 누구도 요른에게 닿지 못하오.",
                  "Rimecavern is the back road to the keep. Unless it is cleared, no one reaches Jorn." },
        progress = { "서리 동굴의 것들은 추위를 먹고 자라오. 불을 가까이 대면 약해지니, 등불을 앞세우시오.",
                     "The things in Rimecavern feed on the cold. Fire weakens them, so carry your lantern before you." },
        done = { "길이 났소. 이제 요른을 깨울 방법이 필요하오.", "The road is made. Now we need a way to wake Jorn." } },
    a2q5 = {
        offer = { "요른은 우리 선조요. 빙하를 막으려 스스로 얼음에 묶였지. 선조의 뿔피리만이 그를 부를 수 있는데, 납골당에 함께 묻혔소.",
                  "Jorn is our forefather. He bound himself in ice to hold back the glacier. Only the Ancestors' Horn can call him, and it lies buried in the ossuary." },
        progress = { "납골당의 선조들은 잠을 깨우는 것을 싫어하오. 뿔피리는 가장 오래된 관 곁에 있을 것이오. 예를 갖추고 가져오시오.",
                     "The ancestors in the ossuary do not like to be woken. The horn will lie beside the oldest coffin. Take it with respect." },
        done = { "이 뿔피리 소리를 들으면 그가 깨어날 것이오. 다만... 깨어난 것이 아직 요른일지는 모르겠소.",
                 "At this horn's call he will wake. Though... whether what wakes is still Jorn, I cannot say." } },
    a2q6 = {
        offer = { "서른 해의 어둠이 그를 바꿔 놓았을 것이오. 그가 우리를 알아보지 못한다면, 편히 쉬게 해 주시오.",
                  "Thirty years of dark will have changed him. If he no longer knows us, give him rest." },
        progress = { "요른은 성채 꼭대기, 빙하와 맞닿은 방에 묶여 있소. 뿔피리를 불면 그가 올 것이오. 그때 그가 누구인지 보시오.",
                     "Jorn is bound at the top of the keep, in the room that meets the glacier. Sound the horn and he will come. Then see who he is." },
        done = { "선조가 마지막에 화로 쪽을 바라보았다고? ...고맙소. 불씨는 이제 땅 밑으로 가야 하오. 균사 지하의 포자 장터를 찾으시오.",
                 "At the end he looked toward the hearth? ...Thank you. The ember must go below ground now. Seek the Spore Market in the Mycelium Deep." } },

    a3q1 = {
        offer = { "포자가 장터까지 날아들어. 들이마신 사람은 숲으로 걸어 들어가서 돌아오지 않아. 버섯 숲부터 솎아 줘.",
                  "Spores drift all the way into the market. Whoever breathes them walks into the forest and does not return. Thin out the Toadstool Wood first." },
        progress = { "숲에 들어가면 숨을 짧게 쉬어. 포자가 짙은 데는 버섯이 크게 자란 곳이야. 그 버섯부터 쓰러뜨려.",
                     "Breathe short in the wood. The spores are thickest where the mushrooms grow tall. Bring those down first." },
        done = { "공기가 한결 맑아졌어. 오늘은 아무도 숲으로 걸어 들어가지 않았어.", "The air is cleaner already. No one walked into the forest today." } },
    a3q2 = {
        offer = { "약을 만들려면 빛나는 균핵이 필요해. 발광 동굴 깊은 곳에서만 자라지. 포자에 홀린 사람들을 되돌릴 수 있을지도 몰라.",
                  "For the remedy I need a glowing sclerotium. It grows only deep in the Glowmoss Caverns. It may bring back those the spores have taken." },
        progress = { "발광 동굴은 이름처럼 밝아. 그래서 오히려 뭐가 숨어 있는지 안 보여. 빛이 가장 센 곳 아래를 살펴.",
                     "The Glowmoss Caverns are as bright as the name says, which is why you cannot see what hides there. Look beneath the brightest light." },
        done = { "이거면 돼. 그런데 깨어난 사람들이 하나같이 같은 말을 해. '왕이 부른다'고.",
                 "This will do. And those who wake all say the same thing: 'The king is calling.'" } },
    a3q3 = {
        offer = { "굴에서 벌레가 끝도 없이 기어 나와. 알을 낳는 어미가 있어. 그룰라를 잡지 않으면 장터가 먼저 먹힐 거야.",
                  "The burrow pours out vermin without end. There is a mother laying them. Unless Grulla dies, the market will be eaten first." },
        progress = { "그룰라는 굴 맨 끝, 알이 쌓인 방에 있어. 새끼들은 끝없이 나오니까 어미만 노려. 알부터 밟으면 더 꼬여.",
                     "Grulla is at the very end of the burrow, in the egg chamber. The young never stop coming, so go for the mother. Crush the eggs and more will swarm." },
        done = { "굴이 조용해졌어. 이제 뿌리길로 내려갈 수 있겠다.", "The burrow has gone quiet. Now the root road can be walked." } },
    a3q4 = {
        offer = { "썩은 뿌리길은 균왕의 정원으로 이어져. 뿌리가 썩은 건 병이 아니야. 누군가 숲 전체를 하나로 엮고 있어.",
                  "The Rotroot Warrens lead to the Sporelord's Garden. The rot in the roots is no sickness. Someone is weaving the whole forest into one." },
        progress = { "뿌리길에서는 길이 저절로 바뀌는 것 같을 거야. 뿌리가 움직이는 거니까. 썩은 냄새가 짙어지는 쪽으로 가.",
                     "In the Rotroot Warrens the path will seem to shift by itself. The roots are moving. Go where the smell of rot is strongest." },
        done = { "뿌리가 다시 숨을 쉬어. 하지만 심부가 남았어.", "The roots breathe again. But the heart remains." } },
    a3q5 = {
        offer = { "심부를 지키는 건 오르그야. 원래는 숲지기였는데, 뿌리에 삼켜져서 이제는 뿌리가 그를 움직여.",
                  "Org guards the heart. He was a forester once. The roots swallowed him, and now the roots move him." },
        progress = { "오르그를 쓰러뜨리면 뿌리도 놓아줄 거야. 그 사람 이름을 불러 줘. 혹시 기억할지도 모르잖아.",
                     "Bring Org down and the roots will let him go. Call him by his name. He might remember it." },
        done = { "오르그... 마지막엔 사람의 눈이었다니 다행이야.", "Org... I am glad his eyes were a man's at the end." } },
    a3q6 = {
        offer = { "미카르는 태양이 꺼지자 이렇게 말했어. 빛이 필요 없는 세상을 만들겠다고. 모두가 버섯처럼 어둠을 먹고 살면 된다고. 그 정원을 끝내 줘.",
                  "When the sun went out, Mykarr said he would make a world that needs no light, where everyone feeds on the dark like fungus. End that garden." },
        progress = { "균왕의 정원은 아름다워. 그게 제일 위험해. 무엇이 피어 있든 꺾지 말고, 곧장 미카르에게 가.",
                     "The Sporelord's Garden is beautiful. That is the danger. Whatever is blooming, do not pick it. Go straight to Mykarr." },
        done = { "숲이 놓여났어. 불씨를 들고 위로 올라가. 태양이 떨어진 곳, 마지막 등불에서 등불지기들이 기다리고 있어.",
                 "The forest is released. Take the ember up and out. Where the sun fell, at Last Lantern, the lantern-bearers are waiting." } },

    a4q1 = {
        offer = { "왔군, 형제여. 재의 평원에서 군단이 일어나고 있다. 태양과 함께 타 죽은 자들이지. 놈들이 등불에 닿기 전에 막아야 한다.",
                  "You came, sibling. A legion is rising on the Cinder Flats, those who burned with the sun. They must be stopped before they reach the lantern." },
        progress = { "재의 평원에서는 쓰러뜨린 놈이 다시 일어난다. 확실히 끝내라. 재가 흩어질 때까지 등을 보이지 마라.",
                     "On the Cinder Flats, what you strike down gets up again. Finish them. Do not turn your back until the ash has scattered." },
        done = { "숨 돌릴 틈이 생겼다. 잘 싸웠다.", "That buys us breath. Well fought." } },
    a4q2 = {
        offer = { "태양은 떨어지며 산산이 부서졌다. 그 파편 하나가 흑요석 회랑에 있다. 파편이 있어야 제단의 문이 열린다.",
                  "The sun shattered as it fell. One shard lies in the Obsidian Galleries. Without a shard, the altar's gate stays shut." },
        progress = { "흑요석 회랑은 거울 같다. 보이는 것의 반은 비친 그림자다. 파편은 열기로 찾아라. 그것만은 아직 뜨겁다.",
                     "The Obsidian Galleries are like a mirror; half of what you see is reflection. Find the shard by its heat. That alone is still warm." },
        done = { "식었는데도 손이 델 것 같군. 이것이 태양이었다.", "Cold, and still it nearly burns the hand. This was the sun." } },
    a4q3 = {
        offer = { "움브라엘은 포로들에게 재를 캐게 한다. 잿더미 광산의 감독관 바르그가 그 채찍이다.",
                  "Umbrael sets his captives to mining ash. Overseer Varg of the Ashpit Mines is his whip." },
        progress = { "바르그는 갱도 가장 깊은 곳에서 채찍을 휘두른다. 포로들에게 손대지 마라. 놈만 쓰러뜨리면 사슬은 저절로 풀린다.",
                     "Varg cracks his whip in the deepest shaft. Leave the captives be. Bring him down and the chains will fall away on their own." },
        done = { "광산의 사슬이 풀렸다. 살아남은 이들은 우리가 거두겠다.", "The mine's chains are broken. We will take in the survivors." } },
    a4q4 = {
        offer = { "균열에서 전령이 나왔다. 넥스. 움브라엘보다 더 깊은 곳의 목소리를 전하는 자다. 그 목소리가 누구 것인지 알아야 한다.",
                  "A herald has come out of the Rift. Nex. It carries a voice from somewhere deeper than Umbrael. We must learn whose." },
        progress = { "넥스는 말로 싸운다. 놈의 목소리에 귀 기울이지 마라. 다만 마지막 한 마디는 들어 두어라. 그것이 우리가 알아야 할 이름이다.",
                     "Nex fights with words. Do not listen to its voice. But hear its last word. That is the name we need." },
        done = { "'빛을 삼킨 자'... 넥스가 그렇게 말했다고? 그렇다면 움브라엘조차 하수인이로군.",
                 "'The Light-Eater'... Nex said that? Then even Umbrael is only a servant." } },
    a4q5 = {
        offer = { "일식의 계단을 지키는 자들을 쓸어 내라. 제단까지 길을 내는 것은 모든 등불지기의 소원이었다.",
                  "Sweep the guardians from the Eclipse Stair. Opening the way to the altar has been the wish of every lantern-bearer." },
        progress = { "계단을 지키는 자들은 일식이 짙어질수록 강해진다. 쉬지 말고 올라가라. 멈추면 어둠이 따라잡는다.",
                     "The stair's guardians grow stronger as the eclipse deepens. Climb without resting. Stop, and the dark catches up." },
        done = { "서른 해 만에 제단이 보인다.", "For the first time in thirty years, the altar is in sight." } },
    a4q6 = {
        offer = { "움브라엘은 태양의 주검에 앉아 남은 온기를 빨아 먹고 있다. 놈을 끌어내려라. 그리고 태양의 심지를 가져와라.",
                  "Umbrael sits on the sun's corpse, drinking what warmth is left. Pull him down. And bring back the sun's wick." },
        progress = { "움브라엘은 태양의 온기로 버틴다. 놈이 주검에서 떨어지게 만들어라. 그러면 놈도 그저 그림자일 뿐이다.",
                     "Umbrael lives on the sun's warmth. Force him off the corpse, and he is only a shadow." },
        done = { "태양의 심지다. 하지만 불을 붙일 불꽃이 없구나. 첫 불꽃은 별 없는 봉우리에 있다. 넥스의 주인도 거기 있을 것이다. 가라, 형제여.",
                 "The sun's wick. But there is no flame to light it. The First Flame is on the Starless Peak, and so, I think, is Nex's master. Go, sibling." } },

    a5q1 = {
        offer = { "불씨를 든 사람을 서른 해 기다렸어요. 정상까지는 멀어요. 비탈의 망령들부터 물리쳐야 야영지가 버팁니다.",
                  "I have waited thirty years for someone carrying an ember. The summit is far. First drive the wraiths from the slope, or this camp will not hold." },
        progress = { "망령들은 바람을 타고 와요. 바람 소리가 사람 목소리처럼 들리면 곧 온다는 뜻이에요.",
                     "The wraiths come on the wind. When the wind starts to sound like voices, they are near." },
        done = { "오늘 밤은 모닥불을 크게 피워도 되겠어요.", "Tonight we can build the fire high." } },
    a5q2 = {
        offer = { "별이 사라지기 전에 그린 지도가 있어요. 얼어붙은 폭포 속에 숨겨 두었죠. 정상으로 가는 길은 별자리를 따라 나 있어요.",
                  "There is a chart drawn before the stars vanished. I hid it in the Frozen Falls. The way to the summit follows the constellations." },
        progress = { "폭포는 얼어붙은 채로 멈춰 있어요. 지도는 얼음 뒤의 동굴, 물이 떨어지던 자리 바로 뒤에 있어요.",
                     "The falls are frozen where they stand. The chart is in the cave behind the ice, right where the water used to fall." },
        done = { "이 지도예요. 보세요, 별이 있던 자리마다 지금은 구멍이 나 있어요. 누가 하나씩 먹어 치운 거예요.",
                 "This is it. Look: where each star stood there is now a hole. Someone ate them, one by one." } },
    a5q3 = {
        offer = { "벨란은 제 스승이었어요. 관측소에서 별이 꺼지는 걸 끝까지 지켜보다가, 어느 날부터 어둠을 향해 말을 걸기 시작했죠.",
                  "Velan was my teacher. He watched the stars go out from the observatory to the very last, and one day he began speaking to the dark." },
        progress = { "스승님은 관측소 꼭대기, 망원경 앞에 계실 거예요. 어둠을 향해 무슨 말을 하시든... 대답하지 마세요.",
                     "My teacher will be at the top of the observatory, before the telescope. Whatever he says to the dark... do not answer." },
        done = { "스승님은 무엇을 보셨던 걸까요. ...수첩에 이름이 하나 적혀 있네요. 녹턴.",
                 "What did he see, I wonder. ...There is one name in his notebook. Nocturne." } },
    a5q4 = {
        offer = { "공허 설원을 건너야 해요. 그곳의 눈은 내리는 게 아니라 하늘에서 떨어져 나온 어둠이에요.",
                  "You must cross the Voidsnow Fields. The snow there does not fall. It is darkness flaking off the sky." },
        progress = { "설원에서는 등불이 평소보다 빨리 약해져요. 멈추지 말고 건너세요. 발자국이 사라지기 전에요.",
                     "On the fields your lantern weakens faster than anywhere else. Cross without stopping, before your footprints vanish." },
        done = { "설원을 건넌 사람은 당신이 처음이에요.", "You are the first to cross those fields." } },
    a5q5 = {
        offer = { "회랑을 지키는 세렌은 첫 불꽃의 마지막 수호자였어요. 녹턴은 그녀를 죽이지 않았어요. 빛을 지키던 마음을 먹어 버렸죠.",
                  "Seren, who guards the halls, was the First Flame's last warden. Nocturne did not kill her. It ate the part of her that guarded the light." },
        progress = { "세렌에게 불씨를 보여 주세요. 그녀 안에 아직 지키던 마음이 조금이라도 남아 있다면, 알아볼 거예요.",
                     "Show Seren your ember. If any of the heart that guarded the light remains in her, she will know it." },
        done = { "세렌이 길을 비켜 주었군요. 이제 정상이에요.", "Seren has stepped aside. Now, the summit." } },
    a5q6 = {
        offer = { "녹턴은 태양을 삼켰고, 별을 삼켰고, 이제 첫 불꽃 곁에 웅크리고 있어요. 그 불만은 삼키지 못했거든요. 당신의 불씨와 태양의 심지를 가지고 올라가세요.",
                  "Nocturne swallowed the sun, then the stars, and now it crouches beside the First Flame, the one fire it could not swallow. Take your ember and the sun's wick, and climb." },
        progress = { "녹턴은 당신의 불씨를 가장 탐낼 거예요. 그러니 끝까지 꺼뜨리지 마세요. 그게 녹턴이 삼키지 못하는 유일한 것이니까요.",
                     "Nocturne will want your ember above all. So do not let it go out, to the very end. It is the one thing Nocturne cannot swallow." },
        done = { "보세요... 동쪽이 밝아 와요. 서른 해 만의 새벽이에요.", "Look... the east is growing light. The first dawn in thirty years." } },
}

-- What each act's boss says on noticing the hero and on dying.
S.bosses = {
    brine    = { wake = { "등불이라... 그 불도 내가 꺼 주마.", "A lantern... I will put that one out too." },
                 die  = { "바다가... 조용하구나...", "The sea... is quiet..." } },
    jorn     = { wake = { "화로는... 어디냐... 춥구나.", "Where... is the hearth... so cold." },
                 die  = { "따뜻하다... 이제 됐다.", "Warm... it is enough." } },
    mykarr   = { wake = { "빛을 들고 내 정원에 들어오다니. 무례하구나.", "Bringing light into my garden. How rude." },
                 die  = { "뿌리는... 기억한다...", "The roots... will remember..." } },
    umbrael  = { wake = { "태양은 죽었다. 나는 그 무덤을 지킬 뿐이다.", "The sun is dead. I merely keep its grave." },
                 die  = { "주인이시여... 불이... 옵니다...", "Master... the fire... is coming..." } },
    nocturne = { wake = { "작은 불씨야. 너도 내 안에서 쉬어라.", "Little ember. Come and rest inside me too." },
                 die  = { "빛... 눈이 부시구나...", "Light... how it dazzles..." } },
}

-- Shown once when the last quest of each act (before the fifth) is handed in: the act's close,
-- under its own title, before the road leads on.
S.epilogues = {
    { title = { "등대의 불", "The Lighthouse Burns" },
      { "서른 해 만에 등대의 불빛이 바다를 쓸었다. 빛이 닿는 곳마다 물 위를 떠돌던 주검들이 하나둘 가라앉았다. 이번에는 다시 떠오르지 않았다.",
        "For the first time in thirty years the lighthouse beam swept the sea. Wherever it touched, the drifting dead sank one by one. This time they did not rise again." },
      { "당신은 등대의 불에서 불씨를 덜어 등불에 옮겨 담았다. 그 불이 수평선을 넘어갈 때, 빛이 닿지 않는 먼 곳에서 무언가가 그 불을 보았다.",
        "You took an ember from the lighthouse flame into your lantern. As its light passed over the horizon, something far off, where no light reaches, saw that fire." },
      { "고원으로 가는 길은 눈에 묻혀 있다. 산허리에 가늘게 걸린 연기 한 줄기만이 화롯골이 아직 살아 있음을 알려 준다.",
        "The road to the highlands lies buried in snow. Only a thin thread of smoke on the mountainside says that Hearthhollow still lives." } },
    { title = { "선조의 잠", "The Ancestor Sleeps" },
      { "요른이 쓰러지자 빙하가 길게 울었다. 서른 해 동안 그를 묶어 두었던 얼음이 갈라지고, 그 아래로 김이 오르는 검은 틈이 드러났다.",
        "When Jorn fell, the glacier let out a long groan. The ice that had bound him for thirty years split, baring a black cleft with steam rising from it." },
      { "그날 밤 화롯골 사람들은 화로 앞에서 요른의 이름을 노래했다. 선조가 마지막에 화로 쪽을 바라보았다는 이야기는 고원의 모든 집으로 퍼졌다.",
        "That night the people of Hearthhollow sang Jorn's name before the hearth. The tale that their ancestor had turned toward the hearth at the last spread to every house on the highlands." },
      { "틈 아래에서 축축한 바람이 올라온다. 단내와 썩은 내가 뒤섞인 바람이다. 불씨는 이제 땅 밑으로 내려간다.",
        "A damp wind rises from the cleft, sweet and rotten at once. The ember goes beneath the earth now." } },
    { title = { "숲이 놓여나다", "The Forest Lets Go" },
      { "미카르가 쓰러지자 정원의 꽃들이 한꺼번에 시들었다. 뿌리가 사람의 뼈를 놓아주는 소리가 숲 전체에 오래도록 울렸다.",
        "When Mykarr fell, every bloom in the garden withered at once. The sound of roots letting go of human bones echoed through the whole forest for a long time." },
      { "포자 장터의 등불이 처음으로 버섯빛보다 밝게 타올랐다. 넬은 당신의 불씨를 장터의 등불마다 나누어 붙였다.",
        "For the first time, the Spore Market's lanterns burned brighter than the fungus glow. Nell shared your ember out among every lantern in the market." },
      { "뿌리를 타고 지상으로 올라오니 남쪽 하늘이 핏빛으로 물들어 있었다. 태양이 떨어진 곳이다. 그 빛에는 온기가 없다.",
        "Climbing the roots back to the surface, you find the southern sky stained the colour of blood. It is where the sun fell. That light holds no warmth." } },
    { title = { "태양의 심지", "The Sun's Wick" },
      { "움브라엘이 주검에서 떨어져 나가자 태양에 남아 있던 마지막 온기가 재가 되어 흩어졌다. 그 재 속에서 당신은 태양의 심지를 꺼냈다. 차갑고, 생각보다 가벼웠다.",
        "When Umbrael was torn from the corpse, the last warmth left in the sun scattered as ash. From that ash you drew the sun's wick. It was cold, and lighter than you expected." },
      { "등불지기들은 마지막 등불 앞에 모여 말없이 심지를 바라보았다. 그것에 불을 붙일 불꽃은 별 없는 봉우리 꼭대기에만 남아 있다.",
        "The lantern-bearers gathered before the Last Lantern and looked at the wick in silence. The only flame that can light it remains atop the Starless Peak." },
      { "그날 밤, 봉우리 위의 빈 하늘이 숨을 한 번 들이켰다. 무언가가 당신의 불씨를 알아차렸다.",
        "That night the empty sky above the peak drew in a single breath. Something had noticed your ember." } },
}

-- Shown after the last quest of each difficulty is handed in.
S.endings = {
    {
        { "첫 불꽃이 태양의 심지에 옮겨붙었다. 불은 봉우리를 타고 하늘로 올랐고, 서른 해 만에 세상에 아침이 왔다.",
          "The First Flame took to the sun's wick. Fire climbed the peak into the sky, and for the first time in thirty years morning came to the world." },
        { "그러나 새 태양은 아직 어리고, 어둠은 물러났을 뿐 사라지지 않았다. 녹턴이 쓰러진 자리에는 바닥이 보이지 않는 틈이 남았다.",
          "But the new sun is young, and the dark has only drawn back. Where Nocturne fell, a rift remains whose bottom no one can see." },
        { "등불지기의 일은 끝나지 않았다. 어둠은 더 사나워져 돌아온다. (숙련 난이도가 열렸습니다.)",
          "A lantern-bearer's work is not done. The dark returns fiercer than before. (Veteran difficulty is now open.)" },
    },
    {
        { "두 번째 새벽. 태양은 조금 더 높이 떴다. 그러나 틈은 닫히지 않았고, 그 안에서 무언가 당신의 이름을 배웠다. (고난 난이도가 열렸습니다.)",
          "A second dawn. The sun stands a little higher. But the rift has not closed, and something inside it has learned your name. (Torment difficulty is now open.)" },
    },
    {
        { "세 번째 새벽이 밝자 틈이 크게 벌어졌다. 그 아래는 심연이다. 녹턴은 그곳에서 올라온 수많은 것 가운데 하나였을 뿐이다.",
          "With the third dawn the rift yawned wide. Beneath it lies the Abyss. Nocturne was only one of the many things that climbed out of it." },
        { "심연에는 바닥이 없다. 내려갈수록 어둠은 짙어지고, 그 속에 묻힌 것들은 더 밝게 빛난다. (심연이 열렸습니다. 차원문에서 들어갈 수 있습니다.)",
          "The Abyss has no bottom. The deeper you go the thicker the dark, and the brighter the things buried in it shine. (The Abyss is open. Enter it from the Waygate.)" },
    },
}
