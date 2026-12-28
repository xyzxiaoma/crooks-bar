import type { CharacterId } from './types.js';

export interface CharacterProfile {
  id: CharacterId;
  name: string;
  title: string;
  englishName: string;
  species: string;
  tagline: string;
  portraitUrl: string;
  accentColor: string;
  suitColor: string;
  /** AI behavioral traits (used ONLY when controlled by AI; human play is 100% fair). */
  aiStyle: {
    /** Tendency to inflate asking prices (0..1) */
    greed: number;
    /** Tendency to bluff convincingly with bombs (0..1) */
    bluffSkill: number;
    /** Tendency to take risky buys (0..1) */
    riskAppetite: number;
    /** Random noise / unpredictability (0..1) */
    chaos: number;
  };
  quips: {
    pitchGold: string[];
    pitchBomb: string[];
    pitchSpecial: string[];
    buyBold: string[];
    passSuspicious: string[];
    swindleSuccess: string[];
    bombSelf: string[];
    rouletteSurvive: string[];
    rouletteDie: string[];
    peekShock: string[];
    swapEvil: string[];
    rentPaid: string[];
    rentBroke: string[];
  };
}

export const CHARACTERS: Record<CharacterId, CharacterProfile> = {
  'don-porky': {
    id: 'don-porky',
    name: '猪老大',
    title: '“金牙”猪老大',
    englishName: 'Don Porky',
    species: '暴发户黑猪',
    tagline: '“哥还能坑你？这价我都亏哭了！”',
    portraitUrl: '/assets/characters/don-porky.jpg',
    accentColor: '#e2a83c',
    suitColor: '#2a2d36',
    aiStyle: {
      greed: 0.85,
      bluffSkill: 0.55,
      riskAppetite: 0.65,
      chaos: 0.35,
    },
    quips: {
      pitchGold: [
        '哥还能坑你？这价我都亏哭了！',
        '半条街都是我开的，这盒纯金保真！',
        '兄弟价！再墨迹我可涨价了！',
      ],
      pitchBomb: [
        '哎呀好货不等人，买到就是赚到！',
        '绝对稳赚！老猪拿这颗大金牙担保！',
        '快拿走快拿走，别说哥没照顾你！',
      ],
      pitchSpecial: [
        '这玩意儿刺激，敢买才是真爷们！',
        '今天这局势，这盒子你非买不可！',
      ],
      buyBold: [
        '小钱！老子直接一口吞了！',
        '这点筹码洒洒水，开盒！',
      ],
      passSuspicious: [
        '切，拿我当冤大头？滚蛋！',
        '太贵了，降点价再跟哥谈！',
      ],
      swindleSuccess: [
        '哈哈哈！这届冤大头真好骗！',
        '多谢老板打赏，走好不送！',
      ],
      bombSelf: [
        '妈的！进货商坑我！！',
        '草，墨镜滑下来没看清！！',
      ],
      rouletteSurvive: [
        '呼……老猪命硬，阎王不敢收！',
        '吓得雪茄都断了……没事没事！',
      ],
      rouletteDie: [
        '我的金牙……别拔我的金牙……',
      ],
      peekShock: [
        '嗯？让我推下墨镜瞧一眼……嘿嘿！',
      ],
      swapEvil: [
        '嘿嘿，给兄弟加点“惊喜”！',
      ],
      rentPaid: [
        '拿去拿去，这点房租老子不眨眼！',
      ],
      rentBroke: [
        '宽限两天行不行啊老猫头鹰？！',
      ],
    },
  },
  clucky: {
    id: 'clucky',
    name: '歪嘴鸡',
    title: '“神算”歪嘴鸡',
    englishName: 'Clucky',
    species: '焦虑尖叫公鸡',
    tagline: '“信我信我信我！绝对不是雷咯咯哒！”',
    portraitUrl: '/assets/characters/clucky.jpg',
    accentColor: '#e04f3e',
    suitColor: '#7a522c',
    aiStyle: {
      greed: 0.45,
      bluffSkill: 0.4,
      riskAppetite: 0.5,
      chaos: 0.9,
    },
    quips: {
      pitchGold: [
        '真的真的是金币！我发誓咯咯哒！',
        '我手在抖是因为太激动了，真不是心虚！',
        '快买啊！不买你晚上睡不着觉！',
      ],
      pitchBomb: [
        '信我信我信我！绝对不是雷咯咯哒！',
        '哈哈哈哈里面绝对没滴答响！买吧！',
        '清仓甩卖！别看我出汗，酒馆太热了！',
      ],
      pitchSpecial: [
        '这玩意儿邪门得很……谁爱要谁拿走！',
        '哎呀呀呀，算卦说今天必有血光之灾！',
      ],
      buyBold: [
        '拼了咯咯哒！富贵险中求！',
        '我掐指一算这盒必发财！买了！',
      ],
      passSuspicious: [
        '不对劲！你眼神飘了！我不买！',
        '你以为我眼镜厚就看不出来？过！',
      ],
      swindleSuccess: [
        '咯咯咯咯哒！！真有人上当啦！！',
        '哎哟喂！对不住咯，我也是逼不得已！',
      ],
      bombSelf: [
        '我就知道！！我早算到今天犯太岁！！',
        '完了完了完了，鸡毛都要炸秃了！！',
      ],
      rouletteSurvive: [
        '咯咯哈哈哈！！没响！！老天爷保佑我！！',
        '心脏停了三秒……哇哈哈哈我还活着！！',
      ],
      rouletteDie: [
        '咕……早说今天不宜出门……',
      ],
      peekShock: [
        '让我把镜片擦擦……哇塞！！',
      ],
      swapEvil: [
        '嘻嘻嘻……谁也别想好过咯咯哒！',
      ],
      rentPaid: [
        '肉疼死了……全是我辛辛苦苦倒腾来的钱！',
      ],
      rentBroke: [
        '不要啊房东！我把眼镜押给你行不行？！',
      ],
    },
  },
  'madame-foxy': {
    id: 'madame-foxy',
    name: '狐老板',
    title: '“红桃”狐老板',
    englishName: 'Madame Foxy',
    species: '黑心古董红狐',
    tagline: '“亲爱的，这盒真是亏本让给你的~”',
    portraitUrl: '/assets/characters/madame-foxy.jpg',
    accentColor: '#c93c5e',
    suitColor: '#6b1d2f',
    aiStyle: {
      greed: 0.6,
      bluffSkill: 0.92,
      riskAppetite: 0.45,
      chaos: 0.2,
    },
    quips: {
      pitchGold: [
        '亲爱的，这盒真是亏本让给你的~',
        '古董行内部友情价，错过可就没了哦。',
        '看在老熟人的面子上，便宜点归你吧~',
      ],
      pitchBomb: [
        '哎呀，这件宝贝最衬你的气质了~',
        '放心，我怎么舍得坑亲爱的呢？',
        '这个价位你还要犹豫？真不可爱~',
      ],
      pitchSpecial: [
        '一点小刺激，能让今晚更有意思呢~',
        '谁拿走它，今晚的风向就要变了哦。',
      ],
      buyBold: [
        '既然如此有诚意，那我收下了~',
        '优雅的赌徒从不犹豫，开盒吧。',
      ],
      passSuspicious: [
        '呵呵，这种小伎俩骗骗猪老大还行~',
        '太没诚意了呢，留给下家吧。',
      ],
      swindleSuccess: [
        '哎呀真遗憾~ 下次记得多长个心眼哦。',
        '谢谢惠顾，祝你好运呢亲爱的~',
      ],
      bombSelf: [
        '……可恶！今晚的妆全毁了！',
        '你们这群不懂怜香惜玉的蠢货！！',
      ],
      rouletteSurvive: [
        '呼……差点把我的礼帽吓掉，好险~',
        '瞧，幸运女神还是偏爱美人的。',
      ],
      rouletteDie: [
        '居然……失手了……',
      ],
      peekShock: [
        '让我悄悄看一眼……哦呀，有意思~',
      ],
      swapEvil: [
        '嘘……加点小佐料，别告诉他们哦~',
      ],
      rentPaid: [
        '拿去吧房东，别弄脏我的手套。',
      ],
      rentBroke: [
        '哎呀，账上刚好差一点呢……',
      ],
    },
  },
  'deadpan-shiba': {
    id: 'deadpan-shiba',
    name: '柴探长',
    title: '“冷面”柴探长',
    englishName: 'Deadpan Shiba',
    species: '破产侦探柴犬',
    tagline: '“货真价实。爱买不买。”',
    portraitUrl: '/assets/characters/deadpan-shiba.jpg',
    accentColor: '#d9914b',
    suitColor: '#8d7a5e',
    aiStyle: {
      greed: 0.55,
      bluffSkill: 0.85,
      riskAppetite: 0.4,
      chaos: 0.15,
    },
    quips: {
      pitchGold: [
        '货真价实。爱买不买。',
        '公平价。别浪费大家时间。',
        '里面是钱。信不信随你。',
      ],
      pitchBomb: [
        '货真价实。爱买不买。',
        '自己判断。我从不强卖。',
        '这个价很合理。考虑清楚。',
      ],
      pitchSpecial: [
        '案情有变。建议慎买。',
        '这是个烫手山芋。请便。',
      ],
      buyBold: [
        '按概率算，值得出手。买了。',
        '直觉告诉我没问题。开盒。',
      ],
      passSuspicious: [
        '你的微表情出卖了你。跳过。',
        '溢价太高，拒绝交易。',
      ],
      swindleSuccess: [
        '……这就是轻信他人的代价。',
        '案件终结。收钱。',
      ],
      bombSelf: [
        '……行吧，正好省得交房租了。',
        '算盘打歪了。认栽。',
      ],
      rouletteSurvive: [
        '……啧，居然是空枪。还得继续还债。',
        '运气不错。烟斗差点灭了。',
      ],
      rouletteDie: [
        '终于……下班了……',
      ],
      peekShock: [
        '……原来如此。线索齐了。',
      ],
      swapEvil: [
        '……证物已替换。',
      ],
      rentPaid: [
        '收好。记得开收据。',
      ],
      rentBroke: [
        '口袋比脸还干净。来吧。',
      ],
    },
  },
};

export const CHARACTER_ORDER: CharacterId[] = [
  'don-porky',
  'clucky',
  'madame-foxy',
  'deadpan-shiba',
];

export const LANDLORD_OWL = {
  name: '猫头鹰房东',
  title: '“铁面”猫头鹰房东',
  englishName: 'Landlord Owl',
  portraitUrl: '/assets/characters/landlord-owl.jpg',
  rentQuotes: [
    '房租时间到——给钱，或者听响。',
    '三轮已过。别想在我眼皮底下赖账。',
    '筹码拍桌上，少一个子儿就自己转弹巢。',
  ],
};
