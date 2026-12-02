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

-- Shown on first arriving in each act's town. face = portrait key of the quest giver and the merchant.
S.acts = {
    { quest = "maren", vendor = "tobin",
      intro = { "조류항. 등대가 꺼진 뒤로 바다는 익사한 선원들을 뭍으로 돌려보내고 있다. 등대지기 마렌이 부두에서 당신의 등불을 알아본다.",
                "Tidehaven. Since the lighthouse went dark, the sea has been sending its drowned sailors back ashore. On the quay, Keeper Maren recognises your lantern." },
      idle = { "등대가 다시 켜질 때까지는 나도 잠들지 않을 걸세.", "I will not sleep until the lighthouse burns again." } },
    { quest = "ivar", vendor = "helga",
      intro = { "화롯골. 고원의 사람들은 화로 하나에 온 마을이 모여 겨울을 난다. 장로 이바르는 빙하 속에서 무언가 깨어났다고 말한다.",
                "Hearthhollow. The highlanders winter as one village around a single hearth. Elder Ivar says something has woken inside the glacier." },
      idle = { "화로 곁에 앉으시오. 고원에서는 불을 나누는 것이 인사요.", "Sit by the hearth. On the highlands, sharing fire is how we greet." } },
    { quest = "nell", vendor = "gurum",
      intro = { "포자 장터. 햇빛 없이 자라는 것은 버섯뿐이라, 사람들은 땅 밑으로 내려와 균사 사이에 장을 열었다. 그러나 숲은 더 이상 사람을 반기지 않는다.",
                "Spore Market. Only fungus grows without sunlight, so people came underground and set up market among the mycelium. But the forest no longer welcomes them." },
      idle = { "숨은 얕게 쉬어. 여기 공기에는 늘 뭔가 떠다니니까.", "Breathe shallow. There is always something drifting in the air down here." } },
    { quest = "oren", vendor = "kara",
      intro = { "마지막 등불. 태양이 떨어진 땅의 가장자리에 등불지기들이 세운 최후의 야영지다. 재 속에서 군단이 일어나고, 일식의 군주가 태양의 주검 위에 앉아 있다.",
                "Last Lantern. The final camp the lantern-bearers raised at the edge of the land where the sun fell. A legion rises from the ash, and the Lord of the Eclipse sits upon the sun's corpse." },
      idle = { "등불을 내려놓지 마라, 형제여. 여기서는 꺼진 불이 가장 먼저 죽는다.", "Do not set your lantern down, sibling. Here, the unlit die first." } },
    { quest = "ilsa", vendor = "doran",
      intro = { "별지기 야영지. 봉우리 위에는 별조차 없다. 별지기 일사는 서른 해 동안 빈 하늘을 지켜보며 누군가 불씨를 들고 오기를 기다렸다.",
                "Stargazers' Camp. Above the peak there are not even stars. For thirty years Stargazer Ilsa has watched the empty sky, waiting for someone to come carrying an ember." },
      idle = { "빈 하늘도 오래 보면 무늬가 보여요. 별이 있던 자리의 무늬요.", "Watch an empty sky long enough and you see a pattern. The pattern of where the stars were." } },
}

-- What the quest giver says when offering a quest and when it is handed in.
S.quests = {
    a1q1 = {
        offer = { "해변에 떠밀려 온 것들이 밤마다 마을 울타리를 긁어 대네. 등불을 든 사람이라면 저것들을 돌려보낼 수 있겠지. 난파선 해변부터 치워 주게.",
                  "What washes up on the shore scratches at our fences every night. One who carries a lantern can send them back. Start by clearing the Wreck Shore." },
        done = { "오늘 밤은 울타리가 조용하겠군. 고맙네, 등불지기.", "The fences will be quiet tonight. Thank you, lantern-bearer." } },
    a1q2 = {
        offer = { "등대의 렌즈가 사라졌어. 누군가 떼어 내 소금 습지에 감췄지. 렌즈 없이는 불을 붙여도 바다까지 닿지 않아.",
                  "The lighthouse lens is gone. Someone pried it loose and hid it in the Salt Marsh. Without it, a flame will never reach the sea." },
        done = { "금이 갔지만 쓸 수 있겠어. 이제 불을 지킬 기름이 문제군.", "Cracked, but it will serve. Now the trouble is oil to keep a flame." } },
    a1q3 = {
        offer = { "등대 기름은 갈고리손 바르도가 전부 쓸어 갔네. 밀수꾼 동굴에 쌓아 두고 어둠을 팔아 장사를 하지.",
                  "Hookhand Bardo carried off every drop of lamp oil. He hoards it in the Smugglers' Grotto and trades on the dark." },
        done = { "바르도가 죽었다고? 놈이 죽기 전에 선장 이야기를 하지 않던가. 브라인... 그 이름을 다시 듣게 될 줄이야.",
                 "Bardo is dead? Did he speak of a captain before the end? Brine... I had hoped never to hear that name again." } },
    a1q4 = {
        offer = { "조수 웅덩이 동굴은 등대 지하로 이어지네. 물이 찰 때마다 익사자들이 그 길로 올라오지. 길을 틔워 주게.",
                  "The Tidepool Caverns run under the lighthouse. With every tide the drowned climb up that way. Open the road." },
        done = { "이제 등대 아래로 내려갈 수 있겠군.", "Now the way beneath the lighthouse is open." } },
    a1q5 = {
        offer = { "하층을 떠도는 것은 코르빈일세. 브라인의 일등 항해사였지. 선장이 등대를 끄던 밤, 그가 문을 지켰어.",
                  "The one who haunts the depths is Corvin, Brine's first mate. The night the captain put out the light, he held the door." },
        done = { "코르빈이 쉬게 되었군. 남은 건 선장뿐이야.", "Corvin rests at last. Only the captain remains." } },
    a1q6 = {
        offer = { "브라인은 배를 암초로 끌어들이려고 제 손으로 등대를 껐네. 가라앉은 뒤에도 그 일을 계속하고 있지. 가서 끝내 주게.",
                  "Brine put out the lighthouse with his own hands to lure ships onto the rocks. Drowned, he is still at it. Go and end it." },
        done = { "등대에 다시 불이 들어왔네! 서른 해 만일세. 그 불씨, 고원 너머까지 가져가게. 화롯골의 이바르가 길을 알 걸세.",
                 "The lighthouse burns again! Thirty years it has been. Carry that ember on, past the highlands. Ivar of Hearthhollow knows the road." } },

    a2q1 = {
        offer = { "늑대들이 굶주려 고개까지 내려왔소. 예전엔 불을 무서워했는데, 이제는 불빛을 보고 모여드오.",
                  "The wolves are starving and have come down to the pass. They used to fear fire. Now they gather to its light." },
        done = { "고개가 열렸으니 사냥꾼들이 다시 나갈 수 있겠소.", "With the pass open, our hunters can go out again." } },
    a2q2 = {
        offer = { "우리 화로의 불은 '꺼지지 않는 숯'에서 붙인 것이오. 원래 숯은 얼어붙은 호수 밑에 가라앉았소. 그것이 있어야 화로가 겨울을 넘기오.",
                  "Our hearth was lit from the Unquenched Coal. The coal itself sank beneath the Frozen Mere. Without it the hearth will not last the winter." },
        done = { "아직 따뜻하군... 서른 해를 얼음 밑에 있었는데도.", "Still warm... after thirty years under the ice." } },
    a2q3 = {
        offer = { "수정 광산의 광부들이 돌아오지 않소. 살아 돌아온 한 사람은 수정이 노래했다고, 그 노래에 여왕이 있다고 했소.",
                  "The miners of the Crystal Mine do not come back. The one who did said the crystals sang, and that the song had a queen." },
        done = { "실리스의 노래가 그쳤구려. 광부들의 넋도 이제 내려오겠지.", "Silith's song has stopped. The miners' spirits can come down now." } },
    a2q4 = {
        offer = { "서리 동굴은 성채로 가는 뒷길이오. 그 안의 것들을 치우지 않으면 누구도 요른에게 닿지 못하오.",
                  "The Rime Caves are the back road to the keep. Unless they are cleared, no one reaches Jorn." },
        done = { "길이 났소. 이제 요른을 깨울 방법이 필요하오.", "The road is made. Now we need a way to wake Jorn." } },
    a2q5 = {
        offer = { "요른은 우리 선조요. 빙하를 막으려 스스로 얼음에 묶였지. 선조의 뿔피리만이 그를 부를 수 있는데, 납골당에 함께 묻혔소.",
                  "Jorn is our forefather. He bound himself in ice to hold back the glacier. Only the Ancestor's Horn can call him, and it lies buried in the ossuary." },
        done = { "이 뿔피리 소리를 들으면 그가 깨어날 것이오. 다만... 깨어난 것이 아직 요른일지는 모르겠소.",
                 "At this horn's call he will wake. Though... whether what wakes is still Jorn, I cannot say." } },
    a2q6 = {
        offer = { "서른 해의 어둠이 그를 바꿔 놓았을 것이오. 그가 우리를 알아보지 못한다면, 편히 쉬게 해 주시오.",
                  "Thirty years of dark will have changed him. If he no longer knows us, give him rest." },
        done = { "선조가 마지막에 화로 쪽을 바라보았다고? ...고맙소. 불씨는 이제 땅 밑으로 가야 하오. 균사 지하의 포자 장터를 찾으시오.",
                 "At the end he looked toward the hearth? ...Thank you. The ember must go below ground now. Seek the Spore Market in the Mycelium Deep." } },

    a3q1 = {
        offer = { "포자가 장터까지 날아들어. 들이마신 사람은 숲으로 걸어 들어가서 돌아오지 않아. 버섯 숲부터 솎아 줘.",
                  "Spores drift all the way into the market. Whoever breathes them walks into the forest and does not return. Thin out the Mushroom Wood first." },
        done = { "공기가 한결 맑아졌어. 오늘은 아무도 숲으로 걸어 들어가지 않았어.", "The air is cleaner already. No one walked into the forest today." } },
    a3q2 = {
        offer = { "약을 만들려면 빛나는 균핵이 필요해. 발광 동굴 깊은 곳에서만 자라지. 포자에 홀린 사람들을 되돌릴 수 있을지도 몰라.",
                  "For the remedy I need a glowing sclerotium. It grows only deep in the Glow Caverns. It may bring back those the spores have taken." },
        done = { "이거면 돼. 그런데 깨어난 사람들이 하나같이 같은 말을 해. '왕이 부른다'고.",
                 "This will do. And those who wake all say the same thing: 'The king is calling.'" } },
    a3q3 = {
        offer = { "굴에서 벌레가 끝도 없이 기어 나와. 알을 낳는 어미가 있어. 그룰라를 잡지 않으면 장터가 먼저 먹힐 거야.",
                  "The burrow pours out vermin without end. There is a mother laying them. Unless Grula dies, the market will be eaten first." },
        done = { "굴이 조용해졌어. 이제 뿌리길로 내려갈 수 있겠다.", "The burrow has gone quiet. Now the root road can be walked." } },
    a3q4 = {
        offer = { "썩은 뿌리길은 균왕의 정원으로 이어져. 뿌리가 썩은 건 병이 아니야. 누군가 숲 전체를 하나로 엮고 있어.",
                  "The Rotroot Way leads to the Sporelord's garden. The rot in the roots is no sickness. Someone is weaving the whole forest into one." },
        done = { "뿌리가 다시 숨을 쉬어. 하지만 심부가 남았어.", "The roots breathe again. But the heart remains." } },
    a3q5 = {
        offer = { "심부를 지키는 건 오르그야. 원래는 숲지기였는데, 뿌리에 삼켜져서 이제는 뿌리가 그를 움직여.",
                  "Org guards the heart. He was a forester once. The roots swallowed him, and now the roots move him." },
        done = { "오르그... 마지막엔 사람의 눈이었다니 다행이야.", "Org... I am glad his eyes were a man's at the end." } },
    a3q6 = {
        offer = { "미카르는 태양이 꺼지자 이렇게 말했어. 빛이 필요 없는 세상을 만들겠다고. 모두가 버섯처럼 어둠을 먹고 살면 된다고. 그 정원을 끝내 줘.",
                  "When the sun went out, Mykarr said he would make a world that needs no light, where everyone feeds on the dark like fungus. End that garden." },
        done = { "숲이 놓여났어. 불씨를 들고 위로 올라가. 태양이 떨어진 곳, 마지막 등불에서 등불지기들이 기다리고 있어.",
                 "The forest is released. Take the ember up and out. Where the sun fell, at Last Lantern, the lantern-bearers are waiting." } },

    a4q1 = {
        offer = { "왔군, 형제여. 재의 평원에서 군단이 일어나고 있다. 태양과 함께 타 죽은 자들이지. 놈들이 등불에 닿기 전에 막아야 한다.",
                  "You came, sibling. A legion is rising on the Cinder Flats, those who burned with the sun. They must be stopped before they reach the lantern." },
        done = { "숨 돌릴 틈이 생겼다. 잘 싸웠다.", "That buys us breath. Well fought." } },
    a4q2 = {
        offer = { "태양은 떨어지며 산산이 부서졌다. 그 파편 하나가 흑요석 회랑에 있다. 파편이 있어야 제단의 문이 열린다.",
                  "The sun shattered as it fell. One shard lies in the Obsidian Halls. Without a shard, the altar's gate stays shut." },
        done = { "식었는데도 손이 델 것 같군. 이것이 태양이었다.", "Cold, and still it nearly burns the hand. This was the sun." } },
    a4q3 = {
        offer = { "움브라엘은 포로들에게 재를 캐게 한다. 잿더미 광산의 감독관 바르그가 그 채찍이다.",
                  "Umbrael sets his captives to mining ash. Overseer Varg of the Ashpit Mine is his whip." },
        done = { "광산의 사슬이 풀렸다. 살아남은 이들은 우리가 거두겠다.", "The mine's chains are broken. We will take in the survivors." } },
    a4q4 = {
        offer = { "균열에서 전령이 나왔다. 넥스. 움브라엘보다 더 깊은 곳의 목소리를 전하는 자다. 그 목소리가 누구 것인지 알아야 한다.",
                  "A herald has come out of the Rift. Nex. It carries a voice from somewhere deeper than Umbrael. We must learn whose." },
        done = { "'빛을 삼킨 자'... 넥스가 그렇게 말했다고? 그렇다면 움브라엘조차 하수인이로군.",
                 "'The Light-Eater'... Nex said that? Then even Umbrael is only a servant." } },
    a4q5 = {
        offer = { "일식의 계단을 지키는 자들을 쓸어 내라. 제단까지 길을 내는 것은 모든 등불지기의 소원이었다.",
                  "Sweep the guardians from the Eclipse Stair. Opening the way to the altar has been the wish of every lantern-bearer." },
        done = { "서른 해 만에 제단이 보인다.", "For the first time in thirty years, the altar is in sight." } },
    a4q6 = {
        offer = { "움브라엘은 태양의 주검에 앉아 남은 온기를 빨아 먹고 있다. 놈을 끌어내려라. 그리고 태양의 심지를 가져와라.",
                  "Umbrael sits on the sun's corpse, drinking what warmth is left. Pull him down. And bring back the sun's wick." },
        done = { "태양의 심지다. 하지만 불을 붙일 불꽃이 없구나. 첫 불꽃은 별 없는 봉우리에 있다. 넥스의 주인도 거기 있을 것이다. 가라, 형제여.",
                 "The sun's wick. But there is no flame to light it. The First Flame is on the Starless Peak, and so, I think, is Nex's master. Go, sibling." } },

    a5q1 = {
        offer = { "불씨를 든 사람을 서른 해 기다렸어요. 정상까지는 멀어요. 비탈의 망령들부터 물리쳐야 야영지가 버팁니다.",
                  "I have waited thirty years for someone carrying an ember. The summit is far. First drive the wraiths from the slope, or this camp will not hold." },
        done = { "오늘 밤은 모닥불을 크게 피워도 되겠어요.", "Tonight we can build the fire high." } },
    a5q2 = {
        offer = { "별이 사라지기 전에 그린 지도가 있어요. 얼어붙은 폭포 속에 숨겨 두었죠. 정상으로 가는 길은 별자리를 따라 나 있어요.",
                  "There is a chart drawn before the stars vanished. I hid it in the Frozen Falls. The way to the summit follows the constellations." },
        done = { "이 지도예요. 보세요, 별이 있던 자리마다 지금은 구멍이 나 있어요. 누가 하나씩 먹어 치운 거예요.",
                 "This is it. Look: where each star stood there is now a hole. Someone ate them, one by one." } },
    a5q3 = {
        offer = { "벨란은 제 스승이었어요. 관측소에서 별이 꺼지는 걸 끝까지 지켜보다가, 어느 날부터 어둠을 향해 말을 걸기 시작했죠.",
                  "Velan was my teacher. He watched the stars go out from the observatory to the very last, and one day he began speaking to the dark." },
        done = { "스승님은 무엇을 보셨던 걸까요. ...수첩에 이름이 하나 적혀 있네요. 녹턴.",
                 "What did he see, I wonder. ...There is one name in his notebook. Nocturne." } },
    a5q4 = {
        offer = { "공허 설원을 건너야 해요. 그곳의 눈은 내리는 게 아니라 하늘에서 떨어져 나온 어둠이에요.",
                  "You must cross the Voidsnow Fields. The snow there does not fall. It is darkness flaking off the sky." },
        done = { "설원을 건넌 사람은 당신이 처음이에요.", "You are the first to cross those fields." } },
    a5q5 = {
        offer = { "회랑을 지키는 세렌은 첫 불꽃의 마지막 수호자였어요. 녹턴은 그녀를 죽이지 않았어요. 빛을 지키던 마음을 먹어 버렸죠.",
                  "Seren, who guards the halls, was the First Flame's last warden. Nocturne did not kill her. It ate the part of her that guarded the light." },
        done = { "세렌이 길을 비켜 주었군요. 이제 정상이에요.", "Seren has stepped aside. Now, the summit." } },
    a5q6 = {
        offer = { "녹턴은 태양을 삼켰고, 별을 삼켰고, 이제 첫 불꽃 곁에 웅크리고 있어요. 그 불만은 삼키지 못했거든요. 당신의 불씨와 태양의 심지를 가지고 올라가세요.",
                  "Nocturne swallowed the sun, then the stars, and now it crouches beside the First Flame, the one fire it could not swallow. Take your ember and the sun's wick, and climb." },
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
