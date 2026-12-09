export interface GrammarStructure {
  pattern: string;
  explanation: string;
  examples: string[];
}

export interface B1StretchGuide {
  connectors: string[];
  upgrades: string[];
  stretchPrompt: string;
}

export interface CurriculumUnitSeed {
  slug: string;
  orderIndex: number;
  title: string;
  cefrBand: "A2" | "A2+" | "B1";
  summary: string;
  structures: GrammarStructure[];
  drillSeeds: string[];
  b1Stretch: B1StretchGuide;
}

export const A2_TO_B1_CURRICULUM: CurriculumUnitSeed[] = [
  {
    slug: "present-continuous-vs-simple",
    orderIndex: 1,
    title: "Right Now vs. Routines",
    cefrBand: "A2",
    summary: "Keep 'am/is/are + -ing' for actions happening now and simple present for habits.",
    structures: [
      {
        pattern: "am / is / are + verb-ing",
        explanation: "Use 'be' plus '-ing' for what you are doing right now or working on these days.",
        examples: [
          "I'm practicing my English pronunciation this week.",
          "Right now I'm building a mobile app.",
        ],
      },
      {
        pattern: "Usually / every day + base verb",
        explanation: "Use the base verb (no '-ing') for routines and general facts.",
        examples: [
          "I usually work from home on Fridays.",
          "She drinks coffee before every meeting.",
        ],
      },
    ],
    drillSeeds: [
      "Tell me one project or skill you are working on right now using 'I'm + -ing'.",
      "Contrast what you usually do in the evening with what you are doing tonight.",
      "Describe something a friend or coworker is doing this week using 'is + -ing'.",
    ],
    b1Stretch: {
      connectors: ["while", "even though", "these days"],
      upgrades: [
        "Combine a routine and a current change in one sentence using 'although' or 'while'.",
        "Add a reason with 'because' or 'so that' to justify why your routine changed.",
      ],
      stretchPrompt: "Push the learner to contrast habits with temporary changes using 'while' or 'even though' and explain why.",
    },
  },
  {
    slug: "infinitive-after-how-and-verbs",
    orderIndex: 2,
    title: "How to Do Things & Verb + to",
    cefrBand: "A2",
    summary: "Use 'how to + verb' and 'want/need/try/decide + to + verb' naturally.",
    structures: [
      {
        pattern: "know / learn / figure out + how to + verb",
        explanation: "Always include 'to' between 'how' and the action verb.",
        examples: [
          "I want to learn how to explain technical ideas clearly.",
          "I didn't know how to fix that bug at first.",
        ],
      },
      {
        pattern: "want / need / plan / try + to + verb",
        explanation: "Link two verbs with 'to' instead of jumping straight to the second verb.",
        examples: [
          "I'm trying to speak more smoothly without translating.",
          "We decided to rebuild the interface from scratch.",
        ],
      },
    ],
    drillSeeds: [
      "Say one thing you are learning how to do right now using 'learning how to'.",
      "Tell me something you decided to change recently using 'decided to'.",
      "Say one skill you want to improve this month using 'want to'.",
    ],
    b1Stretch: {
      connectors: ["in order to", "so that", "instead of"],
      upgrades: [
        "Contrast two approaches using 'instead of + verb-ing'.",
        "Explain the purpose of a decision with 'so that' or 'in order to'.",
      ],
      stretchPrompt: "Ask the learner to justify a plan using 'instead of + -ing' or 'so that' in a compound sentence.",
    },
  },
  {
    slug: "past-simple-storytelling",
    orderIndex: 3,
    title: "Telling Past Stories",
    cefrBand: "A2",
    summary: "Stay in past simple for finished events, including irregular verbs and 'didn't + base verb'.",
    structures: [
      {
        pattern: "Subject + past verb (went, made, saw, built)",
        explanation: "Keep past verbs consistent once you anchor a story in the past.",
        examples: [
          "Yesterday I switched to a new phone and set up my apps.",
          "Last weekend we went out for tacos and talked for hours.",
        ],
      },
      {
        pattern: "didn't + base verb",
        explanation: "After 'didn't', return the main verb to its base form.",
        examples: [
          "It didn't work at first, so I checked the logs.",
          "I didn't realize the speaker was muted.",
        ],
      },
    ],
    drillSeeds: [
      "Tell me two things you did yesterday using past tense verbs.",
      "Say something that didn't go as planned recently using 'didn't + base verb'.",
      "Describe a quick problem you solved this week in two past-tense sentences.",
    ],
    b1Stretch: {
      connectors: ["as soon as", "after that", "before", "until"],
      upgrades: [
        "Connect two past events with 'while + past continuous' and past simple.",
        "Explain cause and effect in the past using 'because' or 'so'.",
      ],
      stretchPrompt: "Encourage sequencing multiple past events with 'while + was/were -ing' and 'as soon as'.",
    },
  },
  {
    slug: "questions-with-do-does-did",
    orderIndex: 4,
    title: "Asking Natural Questions",
    cefrBand: "A2",
    summary: "Put 'do / does / did' before the subject in questions instead of statement word order.",
    structures: [
      {
        pattern: "Wh- + do / does / did + subject + base verb?",
        explanation: "English questions need an auxiliary before the subject; the main verb stays in base form.",
        examples: [
          "How did you figure that out so quickly?",
          "What do you usually eat before work?",
        ],
      },
      {
        pattern: "Do you + verb...? / Did you + verb...?",
        explanation: "Start yes/no questions with 'Do' or 'Did' rather than rising intonation alone.",
        examples: [
          "Did you have time to test the update?",
          "Do you prefer working early or late at night?",
        ],
      },
    ],
    drillSeeds: [
      "Ask me a question about my day using 'Did you...'.",
      "Ask a 'What do you...' or 'How do you...' question about habits.",
      "Ask a past 'Why did...' question about a choice someone made.",
    ],
    b1Stretch: {
      connectors: ["I wonder if", "Could you tell me", "Do you know why"],
      upgrades: [
        "Turn a direct question into a polite indirect question ('Do you know where...').",
        "Ask a follow-up question that probes reasoning or tradeoffs.",
      ],
      stretchPrompt: "Challenge the learner to use polite indirect questions like 'Do you know how...' or 'I was wondering if...'.",
    },
  },
  {
    slug: "future-going-to-vs-will",
    orderIndex: 5,
    title: "Plans vs. Quick Decisions",
    cefrBand: "A2+",
    summary: "Use 'going to' for plans already decided and 'will' for spontaneous decisions or predictions.",
    structures: [
      {
        pattern: "am / is / are + going to + verb",
        explanation: "Use 'going to' when you already have a plan or intention.",
        examples: [
          "Tomorrow I'm going to finish the database migration.",
          "We're going to visit my family next month.",
        ],
      },
      {
        pattern: "will / 'll + base verb",
        explanation: "Use 'will' for decisions made in the moment, promises, or predictions.",
        examples: [
          "That sounds smart, I'll try it tonight.",
          "I think the new interface will feel much faster.",
        ],
      },
    ],
    drillSeeds: [
      "Tell me one concrete plan for this week using 'I'm going to'.",
      "Make a quick promise or spontaneous decision using 'I'll'.",
      "Make a prediction about a project or goal using 'I think it will'.",
    ],
    b1Stretch: {
      connectors: ["as long as", "unless", "once"],
      upgrades: [
        "Add a condition to a future plan using 'once' or 'as long as'.",
        "Compare Plan A and Plan B using 'otherwise' or 'in case'.",
      ],
      stretchPrompt: "Ask the learner to attach conditions or backup plans using 'once', 'unless', or 'in case'.",
    },
  },
  {
    slug: "present-perfect-experiences",
    orderIndex: 6,
    title: "Experiences & Recent Results",
    cefrBand: "A2+",
    summary: "Use 'have/has + past participle' for life experiences and actions connected to now.",
    structures: [
      {
        pattern: "have / has + past participle (ever / never / already / yet)",
        explanation: "Use present perfect when the exact past time is not named or the result matters now.",
        examples: [
          "I've already tested the new voice on my phone.",
          "Have you ever traveled solo for work?",
        ],
      },
      {
        pattern: "have / has + past participle + for / since",
        explanation: "Use 'for' with a duration and 'since' with a starting point — not 'since 3 years'.",
        examples: [
          "I've lived here for five years.",
          "I've been into software since college.",
        ],
      },
    ],
    drillSeeds: [
      "Share one thing you have already accomplished this week using 'I've already'.",
      "Say how long you have done a hobby or job using 'for' or 'since'.",
      "Mention something you haven't tried yet but want to try.",
    ],
    b1Stretch: {
      connectors: ["recently", "even though", "which made me"],
      upgrades: [
        "Start with a present perfect experience, then switch cleanly to past simple for specific details.",
        "Use 'have been + -ing' for an ongoing effort.",
      ],
      stretchPrompt: "Prompt the learner to open with present perfect and then zoom into a specific past-simple story.",
    },
  },
  {
    slug: "modals-should-could-might",
    orderIndex: 7,
    title: "Advice, Options & Possibility",
    cefrBand: "A2+",
    summary: "Use 'should', 'could', 'might', and 'have to' without 'to' after modal verbs.",
    structures: [
      {
        pattern: "should / could / might + base verb",
        explanation: "Never put 'to' after should, could, or might — go straight to the base verb.",
        examples: [
          "We could simplify the home screen so it feels calmer.",
          "It might rain later, so we should leave early.",
        ],
      },
      {
        pattern: "have to / don't have to + base verb",
        explanation: "Use 'don't have to' for no obligation (different from 'must not').",
        examples: [
          "You don't have to memorize every rule to speak well.",
          "I have to wake up early tomorrow.",
        ],
      },
    ],
    drillSeeds: [
      "Give a piece of practical advice to a beginner using 'should'.",
      "Suggest two possible weekend options using 'could' or 'might'.",
      "Say one thing you don't have to do anymore thanks to a habit or tool.",
    ],
    b1Stretch: {
      connectors: ["on the other hand", "whereas", "otherwise"],
      upgrades: [
        "Weigh pros and cons of two options using 'could... on the other hand...'.",
        "Use 'should have + past participle' to reflect on a past choice.",
      ],
      stretchPrompt: "Ask the learner to weigh tradeoffs between two options or reflect on what someone should have done.",
    },
  },
  {
    slug: "gerunds-and-prepositions",
    orderIndex: 8,
    title: "Verbs After Prepositions (-ing)",
    cefrBand: "A2+",
    summary: "Use verb-ing after prepositions (without, before, after, good at, interested in) and enjoy/avoid.",
    structures: [
      {
        pattern: "preposition (without / before / after / at / in) + verb-ing",
        explanation: "In English, a verb right after a preposition almost always takes '-ing'.",
        examples: [
          "You get better by speaking every day without overthinking.",
          "Before deploying, I always run the test suite.",
        ],
      },
      {
        pattern: "enjoy / finish / avoid / keep + verb-ing",
        explanation: "These verbs take '-ing', not 'to + verb'.",
        examples: [
          "I really enjoy building small tools for myself.",
          "Keep practicing even when a phrase feels awkward.",
        ],
      },
    ],
    drillSeeds: [
      "Say something you enjoy doing in your free time using 'enjoy + -ing'.",
      "Describe a habit using 'before + -ing' or 'after + -ing'.",
      "Say something you want to do 'without + -ing'.",
    ],
    b1Stretch: {
      connectors: ["instead of", "by + -ing", "despite"],
      upgrades: [
        "Explain a method using 'by + -ing' plus 'instead of + -ing'.",
        "Use a gerund phrase as the subject of a sentence ('Speaking out loud helps...').",
      ],
      stretchPrompt: "Push for gerund subjects or 'by + -ing' explanations describing how to solve a real problem.",
    },
  },
  {
    slug: "comparatives-and-preferences",
    orderIndex: 9,
    title: "Comparing & Explaining Preferences",
    cefrBand: "B1",
    summary: "Compare things naturally with '-er than', 'more ... than', 'not as ... as', and 'prefer X to Y'.",
    structures: [
      {
        pattern: "much + comparative + than / not as + adjective + as",
        explanation: "Use 'much' (not 'more') to intensify comparatives, and 'as...as' for smooth contrasts.",
        examples: [
          "Talking out loud is much faster than typing every reply.",
          "Reading isn't as stressful as speaking on the spot.",
        ],
      },
      {
        pattern: "prefer A to B / would rather + verb + than + verb",
        explanation: "Say 'prefer A to B' (not 'than') and 'would rather + base verb'.",
        examples: [
          "I'd rather practice ten minutes a day than study once a week.",
          "I prefer hands-on projects to long lectures.",
        ],
      },
    ],
    drillSeeds: [
      "Compare two tools or routines using 'much ... than'.",
      "Make a comparison using 'isn't as ... as'.",
      "State a preference using 'I'd rather ... than ...'.",
    ],
    b1Stretch: {
      connectors: ["compared to", "whereas", "the more ... the more"],
      upgrades: [
        "Use 'the more..., the more...' to express a proportional tradeoff.",
        "Support a preference with a concrete example and nuance.",
      ],
      stretchPrompt: "Invite nuanced tradeoffs using 'whereas', 'compared to', or 'the more..., the easier...'.",
    },
  },
  {
    slug: "first-and-second-conditionals",
    orderIndex: 10,
    title: "Real Plans & Hypotheticals (If...)",
    cefrBand: "B1",
    summary: "Separate real future results ('If + present, will') from hypotheticals ('If + past, would').",
    structures: [
      {
        pattern: "If + present simple, ... will / can + verb",
        explanation: "Never put 'will' inside the 'if' clause for real future conditions.",
        examples: [
          "If I practice every morning, I'll feel ready for interviews.",
          "If the voice cuts out, you can just keep talking.",
        ],
      },
      {
        pattern: "If + past simple, ... would / could + verb",
        explanation: "Use past simple + 'would' for imaginary or unlikely situations.",
        examples: [
          "If I had an extra week off, I'd take a road trip.",
          "If I could live anywhere for a year, I'd pick Tokyo.",
        ],
      },
    ],
    drillSeeds: [
      "Make a real future condition using 'If I ..., I'll ...'.",
      "Answer a hypothetical using 'If I had ..., I would ...'.",
      "Describe what you would change about your daily routine if you could.",
    ],
    b1Stretch: {
      connectors: ["even if", "unless", "as long as"],
      upgrades: [
        "Swap 'if not' for 'unless' or add emphasis with 'even if'.",
        "Justify the consequence of a hypothetical with two connected reasons.",
      ],
      stretchPrompt: "Push the learner to use 'unless' or 'even if' and explain the reasoning behind a hypothetical choice.",
    },
  },
  {
    slug: "connectors-and-opinions",
    orderIndex: 11,
    title: "Connecting Ideas & Giving Opinions",
    cefrBand: "B1",
    summary: "Link thoughts with 'although', 'however', 'so that', and 'actually' instead of short choppy clauses.",
    structures: [
      {
        pattern: "Although / Even though + clause, main clause",
        explanation: "Do not add 'but' after 'although' — one connector is enough.",
        examples: [
          "Although I understand native speakers, replying fast still takes effort.",
          "Even though it was late, we kept debugging until it worked.",
        ],
      },
      {
        pattern: "In my experience / Honestly / The main reason is that...",
        explanation: "Use natural spoken openers to buy thinking time while framing an opinion.",
        examples: [
          "Honestly, the main reason is that short daily sessions stick better.",
          "In my experience, real feedback beats passive videos.",
        ],
      },
    ],
    drillSeeds: [
      "Connect two contrasting ideas in one sentence using 'Although' (without 'but').",
      "Give an opinion on work or learning starting with 'In my experience...'.",
      "Explain a decision using 'The main reason is that...'.",
    ],
    b1Stretch: {
      connectors: ["despite the fact that", "on the one hand", "that's why"],
      upgrades: [
        "Build a two-sentence mini-argument: claim + contrast + concrete example.",
        "Respond to a counter-argument politely ('I see what you mean, though...').",
      ],
      stretchPrompt: "Challenge the learner with a friendly counter-opinion so they defend their view with connectors and an example.",
    },
  },
  {
    slug: "relative-clauses-and-clarity",
    orderIndex: 12,
    title: "Explaining Things Clearly (who / that / where)",
    cefrBand: "B1",
    summary: "Describe people, tools, and places smoothly with 'who', 'that', and 'where' — even when you forget a word.",
    structures: [
      {
        pattern: "a person who... / a thing that... / a place where...",
        explanation: "Use relative clauses to explain an idea smoothly instead of stopping for one missing word.",
        examples: [
          "It's a tool that runs locally and remembers my mistakes.",
          "I admire people who stay calm under pressure.",
        ],
      },
      {
        pattern: "what I mean is... / the part that...",
        explanation: "Use 'what' (= 'the thing that') to clarify or emphasize your point.",
        examples: [
          "What I like most is getting feedback without stopping the call.",
          "The part that trips me up is switching tenses mid-story.",
        ],
      },
    ],
    drillSeeds: [
      "Describe an app or gadget you use every day using 'that'.",
      "Describe a type of coworker or friend you appreciate using 'who'.",
      "Emphasize something you enjoy or dislike using 'What I like/hate most is...'.",
    ],
    b1Stretch: {
      connectors: ["which means", "whose", "the reason why"],
      upgrades: [
        "Add a non-defining comment clause with ', which makes it...'.",
        "Explain a complex concept in two smooth sentences without naming the jargon word.",
      ],
      stretchPrompt: "Ask the learner to explain a technical or personal concept using ', which means...' and 'what matters most is...'.",
    },
  },
];
