/* FocusLock AI — interactive browser demo.
 * A dependency-free local simulation of the native macOS study loop.
 * Canvas data, library documents, tutor answers, quiz bank, and worksheet grader are
 * bundled samples plus local scripts. Nothing here makes a network request.
 */
(() => {
  'use strict';

  /* ---------- Constants ---------- */

  const STORAGE_DOCS_KEY = 'focuslock-demo-library-v1';
  const STORAGE_NOTES_KEY = 'focuslock-demo-notes-v1';
  const DEMO_FILE_LIMIT_BYTES = 2_000_000;
  const DEMO_NOTE_LIMIT = 50_000;
  const MODE_ORDER = ['grade', 'quiz', 'explain', 'feynman'];
  const MODES = {
    grade: { label: 'Check Work', icon: 'checks', key: '1' },
    quiz: { label: 'Quiz Me', icon: 'stack', key: '2' },
    explain: { label: 'Explain', icon: 'sparkles', key: '3' },
    feynman: { label: 'Feynman', icon: 'brain', key: '4' }
  };
  const PROVIDERS = {
    OpenAI: { model: 'gpt-4o', key: 'Keychain' },
    Anthropic: { model: 'claude-3-5-sonnet-latest', key: 'Keychain' },
    'Google Gemini': { model: 'gemini-2.5-flash', key: 'Keychain' },
    Ollama: { model: 'llava', key: 'localhost' }
  };
  const LIMITS = {
    maxExcerpts: 6,
    maxReferenceChars: 12_000,
    maxQueryTerms: 16,
    maxHistoryPairs: 6,
    maxHistoryChars: 18_000,
    maxMessageChars: 6_000,
    cooldownSeconds: 150,
    minReflectionWords: 25,
    maxReflectionChars: 4_000
  };

  const PASSAGE =
    'Attention is the beginning of devotion. When you choose one task and return to it patiently, you are not merely finishing work; you are practicing the quiet strength of keeping a promise to yourself. Stay here a little longer. Let the next small step be enough, and trust that steady effort will carry you further than a sudden burst of speed.';

  /* ---------- Bundled sample library (4 default documents, 12 chunks) ---------- */

  const SAMPLE_DOCS = [
    {
      id: 'cell-division',
      title: 'Cell Division — Chapter 8',
      format: 'Sample',
      isSample: true,
      pages: [
        {
          location: 'Page 1',
          text:
            'The cell cycle alternates between interphase and cell division. During interphase, a cell grows, copies its DNA, and checks that everything is ready. Mitosis then divides the nucleus in four stages: prophase, metaphase, anaphase, and telophase. Cytokinesis finishes the job by splitting the cytoplasm into two daughter cells.\n\nDuring prophase, chromatin condenses into visible chromosomes. Each chromosome is made of two sister chromatids held together at a centromere. The spindle begins to form, and the nuclear envelope breaks down. In metaphase, chromosomes line up along the metaphase plate. In anaphase, sister chromatids separate and are pulled toward opposite poles. In telophase, nuclear envelopes reform around the two sets of chromosomes, and the chromosomes begin to decondense.'
        },
        {
          location: 'Page 2',
          text:
            'Why do chromosomes condense before mitosis? Interphase DNA is long and tangled. Condensing packages each DNA molecule into a compact, visible chromosome, which keeps the strands from tangling and makes it possible to separate them accurately. Cells that fail to condense or separate chromosomes correctly can suffer chromosome breaks, aneuploidy, or death.\n\nBefore mitosis begins, DNA replication in S phase produces two copies of every chromosome. The cell also pauses at checkpoints. The G1 checkpoint asks whether the cell is large enough, has enough nutrients, and has received growth signals. The G2 checkpoint checks whether DNA replication is complete and undamaged. The spindle assembly checkpoint during metaphase waits until every chromosome is properly attached to the spindle before anaphase begins.'
        },
        {
          location: 'Page 3',
          text:
            'Checkpoints are controlled by cyclins and cyclin-dependent kinases (CDKs). Cyclin levels rise and fall through the cycle, switching CDKs on at the right time. If DNA is damaged, checkpoint proteins can halt the cycle for repair or trigger apoptosis. When checkpoints fail, mutations accumulate and cells may divide without control, which is a hallmark of cancer.\n\nBinary fission is the simpler form of cell division used by bacteria. The circular chromosome is copied, the cell elongates, and the membrane pinches inward to form two cells. Mitosis and binary fission both make copies, but only mitosis uses a spindle and a nucleus.'
        }
      ]
    },
    {
      id: 'quadratic-functions',
      title: 'Quadratic Functions — Notes',
      format: 'Sample',
      isSample: true,
      pages: [
        {
          location: 'Page 1',
          text:
            'A quadratic function has the form f(x) = ax² + bx + c, where a ≠ 0. Its graph is a parabola. In standard form, the x-coordinate of the vertex is x = −b / (2a), and the axis of symmetry is the vertical line through that x-value.\n\nVertex form is f(x) = a(x − h)² + k. It displays the vertex directly as (h, k). The sign of a tells you which way the parabola opens: if a > 0 it opens upward and the vertex is a minimum; if a < 0 it opens downward and the vertex is a maximum. The domain of every quadratic is all real numbers.\n\nExample: for y = −2(x − 3)² + 8, we have a = −2, h = 3, and k = 8. Because a < 0, the parabola opens downward. The vertex (3, 8) is a maximum, so the maximum value is 8 at x = 3 and the range is y ≤ 8.'
        },
        {
          location: 'Page 2',
          text:
            'The quadratic formula solves ax² + bx + c = 0: x = (−b ± √(b² − 4ac)) / (2a). The discriminant is b² − 4ac. If it is positive, there are two distinct real solutions; if it is zero, there is one repeated real solution; if it is negative, there are no real solutions and the parabola does not cross the x-axis.\n\nYou can also solve by factoring or by completing the square. Completing the square is how vertex form is derived: start with y = ax² + bx + c, factor a from the x-terms, take half of the new x-coefficient, square it, and add and subtract that value inside the parentheses. Keep the equation balanced by undoing the extra term outside.\n\nThe roots, or x-intercepts, are the values where f(x) = 0. They are not the same as the vertex unless the vertex lies on the x-axis (when the discriminant is zero).'
        },
        {
          location: 'Page 3',
          text:
            'Check every algebraic step against the structure of the graph. A common mistake is reading a = −2 and writing that the parabola opens upward; a negative leading coefficient always opens downward. Another common mistake is calling k the maximum without checking the sign of a. When a > 0, k is the minimum value instead.\n\nA quick check for y = −2(x − 3)² + 8: the squared term (x − 3)² is never negative. Multiplying by −2 makes it non-positive, so adding 8 gives y ≤ 8. The largest possible value is 8, at x = 3.\n\nTo graph from vertex form, plot (h, k), then use the step pattern. For a = −2, move 1 unit left or right and 2 units down; move 2 units left or right and 8 units down. Symmetric points around the axis x = h make the sketch accurate.'
        }
      ]
    },
    {
      id: 'photosynthesis',
      title: 'Photosynthesis — Study Guide',
      format: 'Sample',
      isSample: true,
      pages: [
        {
          location: 'Page 1',
          text:
            'Photosynthesis converts light energy into chemical energy stored in glucose. The overall summary is 6 CO₂ + 6 H₂O + light → C₆H₁₂O₆ + 6 O₂. It happens in chloroplasts and has two linked stages: the light-dependent reactions and the Calvin cycle (light-independent reactions).\n\nThe light-dependent reactions occur in the thylakoid membranes. Chlorophyll in photosystem II absorbs light and excites electrons. Water is split to replace those electrons, releasing oxygen as a byproduct and protons inside the thylakoid. The electrons travel down an electron transport chain to photosystem I, which uses light again to reduce NADP⁺ to NADPH. The proton gradient powers ATP synthase, producing ATP from ADP and phosphate.\n\nSo the light reactions make ATP and NADPH, release oxygen, and store energy. They do not make sugar directly. The ATP and NADPH carry energy into the stroma for the next stage.'
        },
        {
          location: 'Page 2',
          text:
            'The Calvin cycle takes place in the stroma, the fluid around the thylakoids. It uses ATP and NADPH from the light reactions to fix carbon dioxide into carbohydrate. Carbon fixation is catalyzed by the enzyme RuBisCO, which attaches CO₂ to a five-carbon sugar (RuBP).\n\nIn reduction, ATP and NADPH convert the resulting three-carbon molecules into G3P, a three-carbon sugar phosphate. Some G3P leaves the cycle to build glucose and other sugars; the rest regenerates RuBP using more ATP. Because the cycle uses energy and reducing power, it stops quickly in the dark even though it does not need light directly.\n\nThe two stages are coupled: light reactions supply ATP and NADPH and receive ADP, NADP⁺, and phosphate back from the Calvin cycle. Without light, the Calvin cycle runs out of ATP and NADPH; without CO₂, the Calvin cycle slows while the light reactions can still produce oxygen.'
        },
        {
          location: 'Page 3',
          text:
            'Several factors can limit the rate of photosynthesis: light intensity, carbon dioxide concentration, and temperature. When one factor is in short supply, adding more of the others will not increase the rate much. A plant with plenty of light and water but low CO₂ will have a slow Calvin cycle, so overall sugar production falls.\n\nPhotosynthesis and cellular respiration are related but opposite in energy flow. Photosynthesis stores energy in glucose and releases oxygen; cellular respiration breaks down glucose and releases energy as ATP, producing carbon dioxide and water. In plants, mitochondria carry out respiration in both light and dark, while chloroplasts carry out photosynthesis only when light is available.\n\nLeaves are adapted for gas exchange: stomata let CO₂ in and O₂ and water vapor out, while guard cells open and close the pores to balance carbon gain against water loss. C4 and CAM plants use special carbon-fixing pathways to reduce water loss in hot or dry environments.'
        }
      ]
    },
    {
      id: 'learning-science',
      title: 'How Learning Works — Evidence Notes',
      format: 'Sample',
      isSample: true,
      pages: [
        {
          location: 'Page 1',
          text:
            'Retrieval practice is the act of pulling information out of memory rather than putting it in again. Closed-book recall, practice questions, and self-testing strengthen memory more than rereading or highlighting. This is called the testing effect: each successful effortful recall makes the memory easier to retrieve later.\n\nWhy does it work? Retrieving a memory changes it, making the path to that information stronger and more flexible. Failure to retrieve is also useful when feedback follows, because it shows what needs another pass. Re-reading feels fluent, but that familiarity can be an illusion of knowing.\n\nA simple routine: read a section once; close the book; write down the main ideas from memory; then check your notes and correct gaps in a different color. Focus on what you could not recall rather than spending equal time on everything.'
        },
        {
          location: 'Page 2',
          text:
            'Spaced practice distributes study sessions over time instead of massing them in one block. Each time you return after a delay, you must retrieve the material again, which strengthens long-term memory and slows forgetting. Spacing feels harder than cramming because each session starts with some forgetting, but that effort is the point.\n\nInterleaving means mixing related topics or problem types within a study session instead of practicing one kind in a long block. For example, alternate quadratic, cell-division, and photosynthesis questions. Interleaving helps you choose the right strategy for each problem, although it can feel less fluent than blocked practice.\n\nBoth spacing and interleaving create desirable difficulties: short-term performance may look worse, while long-term retention and transfer improve. Sleep matters too; memories are consolidated between study sessions.'
        },
        {
          location: 'Page 3',
          text:
            'Elaboration means asking how and why, connecting new ideas to what you already know, and explaining them in your own words. The Feynman technique combines retrieval and elaboration: choose a concept, explain it simply as if teaching someone new, notice where the explanation gets fuzzy or relies on jargon, then return to the source to close those gaps.\n\nMetacognition is monitoring what you actually know. After answering a quiz question, rate your confidence honestly: a lucky guess marked Confident is overconfidence, while a correct answer you can justify is durable knowledge. Use errors as diagnostic information, not as a verdict on ability.\n\nA practical weekly plan: schedule short retrieval sessions on separate days, mix topics, explain the hardest idea aloud from memory, and check your notes afterward. Copying or highlighting alone is usually a weak use of study time.'
        }
      ]
    }
  ];

  const EXTRA_SAMPLE_DOCS = [
    {
      id: 'cell-respiration',
      title: 'Cell Respiration — Lecture Notes',
      format: 'Sample',
      isSample: true,
      pages: [
        {
          location: 'Page 1',
          text:
            'Cellular respiration releases energy from glucose in three main stages. Glycolysis takes place in the cytoplasm, breaks one six-carbon glucose into two three-carbon pyruvate molecules, produces a small amount of ATP, and does not require oxygen. It produces NADH, which carries electrons to later stages.\n\nWhen oxygen is available, pyruvate enters the mitochondrial matrix. The Krebs cycle (citric acid cycle) breaks down acetyl-CoA and produces NADH, FADH₂, ATP, and carbon dioxide. The electron transport chain on the inner mitochondrial membrane uses electrons from NADH and FADH₂ to pump protons, and ATP synthase uses that gradient to make most of the cell\'s ATP. Oxygen is the final electron acceptor and becomes water.\n\nWithout oxygen, cells use fermentation to regenerate NAD⁺ so glycolysis can continue. Lactic acid fermentation occurs in muscles; alcoholic fermentation occurs in yeast. Fermentation yields far less ATP than aerobic respiration.'
        }
      ]
    },
    {
      id: 'trigonometry',
      title: 'Trigonometric Identities — Reference',
      format: 'Sample',
      isSample: true,
      pages: [
        {
          location: 'Page 1',
          text:
            'Trigonometric identities are equations true for every angle where both sides are defined. The Pythagorean identity sin²θ + cos²θ = 1 follows from the unit circle: the point (cos θ, sin θ) lies on x² + y² = 1. Dividing by cos²θ gives 1 + tan²θ = sec²θ, and dividing by sin²θ gives 1 + cot²θ = csc²θ.\n\nReciprocal identities: csc θ = 1/sin θ, sec θ = 1/cos θ, and cot θ = 1/tan θ. Quotient identities: tan θ = sin θ / cos θ and cot θ = cos θ / sin θ. Double-angle identities include sin 2θ = 2 sin θ cos θ and cos 2θ = cos²θ − sin²θ = 1 − 2 sin²θ = 2 cos²θ − 1.\n\nWhen simplifying an expression, rewrite everything in sine and cosine first or look for a Pythagorean pattern. To solve 2 sin θ cos θ = sin θ on [0, 2π), move terms to one side, factor sin θ (2 cos θ − 1) = 0, and solve each factor: θ = 0, π, π/3, 5π/3.'
        }
      ]
    }
  ];

  /* ---------- Quiz bank (tied to bundled sample documents) ---------- */

  const QUIZ_BANK = [
    {
      id: 'q-mitosis-anaphase',
      docId: 'cell-division',
      concept: 'Stages of mitosis',
      question: 'During which phase of mitosis do sister chromatids separate and move toward opposite poles?',
      options: ['Prophase', 'Metaphase', 'Anaphase', 'Telophase'],
      correctIndex: 2,
      explanation: 'Anaphase begins when the spindle pulls sister chromatids apart at their centromeres. In metaphase they are still lined up at the metaphase plate.'
    },
    {
      id: 'q-condense',
      docId: 'cell-division',
      concept: 'Chromosome condensation',
      question: 'Why do chromosomes condense before mitosis?',
      options: [
        'To copy their DNA before the cell divides',
        'To keep long DNA from tangling and make separation accurate',
        'To build the spindle apparatus around the nucleus',
        'To turn back into chromatin before anaphase'
      ],
      correctIndex: 1,
      explanation: 'Condensing packages long, tangled DNA into compact chromosomes. That prevents tangling and lets the spindle separate sister chromatids accurately.'
    },
    {
      id: 'q-g2-checkpoint',
      docId: 'cell-division',
      concept: 'Cell-cycle checkpoints',
      question: 'A cell pauses at the G2 checkpoint. What is it mainly checking?',
      options: [
        'Whether enough ATP is available for binary fission',
        'Whether DNA replication is complete and undamaged',
        'Whether sister chromatids have already separated',
        'Whether cytokinesis has finished pinching the membrane'
      ],
      correctIndex: 1,
      explanation: 'The G2 checkpoint verifies that DNA replication is complete and that the DNA is undamaged before the cell commits to mitosis.'
    },
    {
      id: 'q-vertex-form',
      docId: 'quadratic-functions',
      concept: 'Vertex form',
      question: 'Which form immediately reveals the vertex of a quadratic function?',
      options: [
        'Standard form y = ax² + bx + c',
        'Factored form y = a(x − r₁)(x − r₂)',
        'Vertex form y = a(x − h)² + k',
        'Slope-intercept form y = mx + b'
      ],
      correctIndex: 2,
      explanation: 'In vertex form y = a(x − h)² + k, the vertex is (h, k). Standard form hides it until you compute x = −b / (2a).'
    },
    {
      id: 'q-max-value',
      docId: 'quadratic-functions',
      concept: 'Maximum of a quadratic',
      question: 'For y = −2(x − 3)² + 8, what is the maximum value and where does it occur?',
      options: [
        '8, at x = 3',
        '−2, at x = 8',
        '8, at x = −3',
        'There is no maximum because the parabola opens upward'
      ],
      correctIndex: 0,
      explanation: 'The vertex is (3, 8). Since a = −2 < 0, the parabola opens downward, so k = 8 is the maximum value at x = 3.'
    },
    {
      id: 'q-discriminant',
      docId: 'quadratic-functions',
      concept: 'The discriminant',
      question: 'What does a negative discriminant tell you about a quadratic equation?',
      options: [
        'There are two distinct real solutions',
        'There is exactly one repeated real solution',
        'There are no real solutions',
        'The parabola has no y-intercept'
      ],
      correctIndex: 2,
      explanation: 'The discriminant is b² − 4ac. When it is negative, the parabola never crosses the x-axis, so the equation has no real solutions.'
    },
    {
      id: 'q-light-location',
      docId: 'photosynthesis',
      concept: 'Light reactions',
      question: 'Where do the light-dependent reactions of photosynthesis take place?',
      options: [
        'In the stroma',
        'In the thylakoid membranes',
        'In the mitochondrial matrix',
        'In the cytoplasm'
      ],
      correctIndex: 1,
      explanation: 'Photosystems, chlorophyll, and ATP synthase are embedded in the thylakoid membranes. The stroma is where the Calvin cycle occurs.'
    },
    {
      id: 'q-calvin-job',
      docId: 'photosynthesis',
      concept: 'Calvin cycle',
      question: 'What is the main job of the Calvin cycle?',
      options: [
        'Split water to release oxygen',
        'Fix carbon dioxide into sugar using ATP and NADPH',
        'Pump protons across the thylakoid membrane',
        'Absorb green light with chlorophyll'
      ],
      correctIndex: 1,
      explanation: 'In the stroma, the Calvin cycle uses ATP and NADPH from the light reactions to fix CO₂ into carbohydrate. RuBisCO catalyzes carbon fixation.'
    },
    {
      id: 'q-limiting-co2',
      docId: 'photosynthesis',
      concept: 'Limiting factors',
      question: 'A plant has plenty of light and water but a shortage of CO₂. What happens?',
      options: [
        'The light reactions stop immediately',
        'The Calvin cycle is limited, so sugar production slows',
        'Photosynthesis speeds up to compensate for the missing CO₂',
        'Chlorophyll stops absorbing light'
      ],
      correctIndex: 1,
      explanation: 'CO₂ is the carbon source for the Calvin cycle. When it is scarce, carbon fixation slows, so overall sugar production falls even if light reactions still run.'
    },
    {
      id: 'q-retrieval',
      docId: 'learning-science',
      concept: 'Retrieval practice',
      question: 'You have read a chapter three times. Which activity is likely to strengthen memory more?',
      options: [
        'Rereading it a fourth time',
        'Highlighting every sentence',
        'Closing the book and recalling the main ideas from memory',
        'Copying the chapter word for word'
      ],
      correctIndex: 2,
      explanation: 'Closed-book recall is retrieval practice. Effortful recall strengthens the memory more than rereading or highlighting, which mainly build familiarity.'
    },
    {
      id: 'q-spacing',
      docId: 'learning-science',
      concept: 'Spaced practice',
      question: 'Why does spacing study sessions across days help?',
      options: [
        'It lets the memory disappear completely after each session',
        'Each return requires effortful retrieval, strengthening durable memory',
        'It makes the material easier to recognize on a test',
        'It removes the need to sleep between sessions'
      ],
      correctIndex: 1,
      explanation: 'Spacing makes you retrieve material after some forgetting. That effort, repeated over time, slows forgetting and builds long-term memory.'
    },
    {
      id: 'q-interleaving',
      docId: 'learning-science',
      concept: 'Interleaving',
      question: 'What is interleaving?',
      options: [
        'Studying one topic in a single long block',
        'Mixing related topics or problem types within a study session',
        'Rewriting notes in neater handwriting',
        'Reviewing only your most confident concepts'
      ],
      correctIndex: 1,
      explanation: 'Interleaving mixes related topics or problem types. It feels less fluent than blocked practice but helps you choose the right strategy for each problem.'
    },
    {
      id: 'q-glycolysis',
      docId: 'cell-respiration',
      concept: 'Glycolysis',
      question: 'Where does glycolysis take place, and does it require oxygen?',
      options: [
        'In the mitochondrial matrix; it requires oxygen',
        'In the cytoplasm; it does not require oxygen',
        'On the inner mitochondrial membrane; it requires oxygen',
        'In the cytoplasm; it requires oxygen'
      ],
      correctIndex: 1,
      explanation: 'Glycolysis occurs in the cytoplasm and splits glucose into pyruvate without using oxygen. The Krebs cycle and electron transport chain come later.'
    },
    {
      id: 'q-pythagorean',
      docId: 'trigonometry',
      concept: 'Pythagorean identity',
      question: 'Which expression is equal to sin²θ + cos²θ for every angle θ?',
      options: ['0', '1', '2 sin θ cos θ', 'tan²θ'],
      correctIndex: 1,
      explanation: 'The Pythagorean identity is sin²θ + cos²θ = 1. It follows directly from the unit circle equation x² + y² = 1.'
    }
  ];

  /* ---------- Stop words, topic keywords ---------- */

  const STOP_WORDS = new Set([
    'a', 'about', 'after', 'again', 'all', 'also', 'am', 'an', 'and', 'answer', 'any',
    'are', 'as', 'at', 'be', 'because', 'been', 'before', 'being', 'between', 'both',
    'based', 'but', 'by', 'can', 'could', 'did', 'do', 'does', 'doing', 'done', 'down',
    'during', 'each', 'explain', 'explanation', 'few', 'for', 'from', 'further', 'give',
    'had', 'has', 'have', 'having', 'he', 'help', 'her', 'here', 'hers', 'herself', 'him',
    'himself', 'his', 'how', 'i', 'if', 'in', 'into', 'is', 'it', 'its', 'itself', 'just',
    'learn', 'learning', 'made', 'make', 'makes', 'material', 'materials', 'me', 'memory',
    'more', 'most', 'my', 'myself', 'need', 'no', 'nor', 'not', 'note', 'notes', 'now',
    'of', 'off', 'on', 'once', 'only', 'or', 'other', 'our', 'ours', 'ourselves', 'out',
    'over', 'own', 'please', 'question', 'really', 'actually', 'reference', 'references',
    'said', 'same', 'say', 'says', 'she', 'should', 'show', 'so', 'some', 'something',
    'student', 'study', 'such', 'tell', 'than', 'that', 'the', 'their', 'theirs', 'them',
    'themselves', 'then', 'there', 'these', 'they', 'thing', 'things', 'this', 'those',
    'through', 'to', 'too', 'under', 'until', 'up', 'use', 'using', 'very', 'was', 'we',
    'were', 'what', 'when', 'where', 'which', 'while', 'who', 'whom', 'why', 'will',
    'with', 'would', 'work', 'working', 'works', 'write', 'written', 'you', 'your',
    'yours', 'yourself', 'yourselves', 'hello', 'hi', 'hey', 'thanks', 'thank', 'ok',
    'okay', 'difference', 'compare', 'contrast', 'simply', 'anything', 'sure'
  ]);

  const TOPICS = {
    quadratic: {
      docId: 'quadratic-functions',
      strong: [
        /quadratic/i, /parabola/i, /vertex form/i, /discriminant/i, /quadratic formula/i,
        /completing the square/i, /axis of symmetry/i, /\(x\s*[-−]\s*\d+\)\s*(\^\s*2|²)/i,
        /leading coefficient/i, /x-intercepts?/i
      ],
      weak: [
        /\bvertex\b/i, /\bmaximum\b/i, /\bminimum\b/i, /\broots?\b/i,
        /\bopens?\s+(up|down)/i, /\by\s*=\s*[-−]?\d/i, /\ba\s*=\s*[-−]?\d/i
      ]
    },
    cell: {
      docId: 'cell-division',
      strong: [
        /mitosis/i, /meiosis/i, /chromosom/i, /chromatin/i, /cell cycle/i, /cell division/i,
        /cytokinesis/i, /prophase/i, /metaphase/i, /anaphase/i, /telophase/i, /interphase/i,
        /centromere/i, /sister chromatids?/i, /spindle/i, /checkpoint/i, /cyclins?/i,
        /cdks?/i, /binary fission/i, /dna replication/i, /\bs phase\b/i
      ],
      weak: [/\bcell\b/i, /\bdivides?\b/i, /\bdividing\b/i, /\bdaughter cells?\b/i]
    },
    photosynthesis: {
      docId: 'photosynthesis',
      strong: [
        /photosynth/i, /chloroplast/i, /thylakoid/i, /calvin/i, /rubisco/i,
        /light[- ](?:dependent|reactions?)/i, /\blight reactions?\b/i, /stroma/i,
        /photosystem/i, /chlorophyll/i, /carbon fixation/i, /stomata/i, /guard cells?/i,
        /\bc4\b/i, /\bcam plants?\b/i
      ],
      weak: [/\bnadph\b/i, /\batp\b/i, /\bsugars?\b/i, /\boxygen\b/i, /\bplants?\b/i]
    },
    learning: {
      docId: 'learning-science',
      strong: [
        /retrieval practice/i, /spaced (?:practice|repetition|study)/i, /spacing effect/i,
        /interleav/i, /elaborat/i, /feynman/i, /metacognit/i, /testing effect/i,
        /desirable difficult/i, /forgetting curve/i, /active recall/i, /\bretrieval\b/i,
        /study (?:technique|strategy|routine|plan|habit)/i
      ],
      weak: [
        /\bspaced?\b/i, /\brecall\b/i, /\bconfidence\b/i, /\bflashcards?\b/i,
        /\bmemory\b/i, /\blearning\b/i, /\breread/i, /\bhighlight/i, /\bsleep\b/i
      ]
    },
    respiration: {
      docId: 'cell-respiration',
      strong: [
        /cellular respiration/i, /glycolysis/i, /krebs/i, /citric acid/i,
        /electron transport/i, /oxidative phosphorylation/i, /acetyl[- ]?coa/i,
        /fermentation/i, /lactic acid/i, /mitochondri/i
      ],
      weak: [/\batp synthase\b/i, /\bnadh\b/i, /\bfadh/i]
    },
    trig: {
      docId: 'trigonometry',
      strong: [
        /trigonometry/i, /trigonometric/i, /pythagorean identit/i, /unit circle/i,
        /double[- ]angle/i, /sin²|cos²|tan²/i, /sin\s*2\s*[θθ]/i,
        /\b(?:sine|cosine|tangent)\b/i, /\b(?:sec|csc|cot)\b/i
      ],
      weak: [/\b(?:sin|cos|tan)\b/i, /\bangles?\b/i]
    }
  };

  const TOPIC_LABELS = {
    quadratic: 'quadratic functions',
    cell: 'cell division',
    photosynthesis: 'photosynthesis',
    learning: 'how learning works',
    respiration: 'cellular respiration',
    trig: 'trigonometric identities'
  };

  const EXPLAIN_SUGGESTIONS = [
    'Why do chromosomes condense before mitosis?',
    'Why does vertex form make the maximum easy to see?',
    'How do the light reactions and Calvin cycle connect?',
    'What is retrieval practice and why does it work?'
  ];

  /* ---------- Small utilities ---------- */

  const $ = (selector, root = document) => root.querySelector(selector);
  const $$ = (selector, root = document) => Array.from(root.querySelectorAll(selector));

  function esc(value) {
    return String(value ?? '').replace(/[&<>"']/g, (ch) => ({
      '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
    }[ch]));
  }

  function icon(name, extraClass = '') {
    return `<svg class="icon${extraClass ? ' ' + extraClass : ''}" aria-hidden="true" focusable="false"><use href="#i-${name}"/></svg>`;
  }

  function pad2(n) {
    return String(Math.max(0, n)).padStart(2, '0');
  }

  function formatClock(totalSeconds) {
    const s = Math.max(0, Math.floor(totalSeconds));
    const hours = Math.floor(s / 3600);
    const minutes = Math.floor((s % 3600) / 60);
    const seconds = s % 60;
    return hours > 0
      ? `${pad2(hours)}:${pad2(minutes)}:${pad2(seconds)}`
      : `${pad2(minutes)}:${pad2(seconds)}`;
  }

  function formatCountdown(totalSeconds) {
    const s = Math.max(0, Math.floor(totalSeconds));
    return `${Math.floor(s / 60)}:${pad2(s % 60)}`;
  }

  function formatNumber(n) {
    return Number(n || 0).toLocaleString('en-US');
  }

  function plural(count, one, many) {
    return `${count} ${count === 1 ? one : (many || one + 's')}`;
  }

  function clamp(n, min, max) {
    return Math.min(max, Math.max(min, n));
  }

  function shuffle(items) {
    const arr = items.slice();
    for (let i = arr.length - 1; i > 0; i -= 1) {
      const j = Math.floor(Math.random() * (i + 1));
      [arr[i], arr[j]] = [arr[j], arr[i]];
    }
    return arr;
  }

  function cloneDoc(doc) {
    return {
      id: doc.id,
      title: doc.title,
      format: doc.format,
      isSample: Boolean(doc.isSample),
      pages: doc.pages.map((p) => ({ location: p.location, text: p.text }))
    };
  }

  function docText(doc) {
    return doc.pages.map((p) => p.text).join('\n\n');
  }

  function docCharCount(doc) {
    return doc.pages.reduce((sum, p) => sum + p.text.length, 0);
  }

  function countWords(text) {
    return String(text || '').trim().split(/\s+/).filter(Boolean).length;
  }

  function reflectionWordCount(text) {
    return String(text || '').split(/\s+/).filter((token) => /[\p{L}\p{N}]/u.test(token)).length;
  }

  /* ---------- Persistence (library edits only; never credentials) ---------- */

  function loadLibrary() {
    let docs = null;
    let notes = '';
    try {
      const rawDocs = localStorage.getItem(STORAGE_DOCS_KEY);
      if (rawDocs) docs = JSON.parse(rawDocs);
    } catch {
      docs = null;
    }
    if (!Array.isArray(docs)) {
      docs = SAMPLE_DOCS.map(cloneDoc);
    } else {
      docs = docs
        .filter((d) => d && typeof d.id === 'string' && typeof d.title === 'string' && Array.isArray(d.pages))
        .map((d) => ({
          id: d.id,
          title: String(d.title).slice(0, 240),
          format: String(d.format || 'TEXT').slice(0, 16),
          isSample: Boolean(d.isSample),
          pages: d.pages
            .filter((p) => p && typeof p.text === 'string')
            .map((p) => ({ location: String(p.location || 'Document').slice(0, 80), text: p.text }))
        }))
        .filter((d) => d.pages.length > 0);
    }
    try {
      notes = localStorage.getItem(STORAGE_NOTES_KEY) || '';
    } catch {
      notes = '';
    }
    return { docs, pastedNotes: String(notes).slice(0, DEMO_NOTE_LIMIT) };
  }

  function persistDocs() {
    try {
      localStorage.setItem(STORAGE_DOCS_KEY, JSON.stringify(state.library.docs));
    } catch {
      /* Storage may be unavailable in private or file contexts; the session still works in memory. */
    }
  }

  function persistNotes() {
    try {
      if (state.library.pastedNotes) localStorage.setItem(STORAGE_NOTES_KEY, state.library.pastedNotes);
      else localStorage.removeItem(STORAGE_NOTES_KEY);
    } catch {
      /* Ignore unavailable storage. */
    }
  }

  /* ---------- Local chunking + search/retrieval engine ---------- */

  function splitText(raw, maxChars = 1400, overlap = 160) {
    const normalized = String(raw ?? '').replace(/\r\n?/g, '\n').trim();
    if (!normalized) return [];
    if (normalized.length <= maxChars) return [normalized];
    const safeOverlap = Math.min(Math.max(0, overlap), Math.floor(maxChars / 3));
    const paragraphs = normalized.split(/\n\s*\n/).map((p) => p.trim()).filter(Boolean);
    const chunks = [];
    let current = '';

    const appendCurrent = () => {
      const value = current.trim();
      if (value) chunks.push(value);
      current = '';
    };

    const sliceLongParagraph = (paragraph) => {
      const pieces = [];
      let start = 0;
      while (start < paragraph.length) {
        let end = Math.min(paragraph.length, start + maxChars);
        if (end < paragraph.length) {
          const space = paragraph.lastIndexOf(' ', end);
          if (space > start + Math.floor(maxChars * 0.55)) end = space;
        }
        const piece = paragraph.slice(start, end).trim();
        if (piece) pieces.push(piece);
        if (end >= paragraph.length) break;
        start = Math.max(start + 1, end - safeOverlap);
      }
      return pieces;
    };

    for (const paragraph of paragraphs) {
      if (paragraph.length > maxChars) {
        appendCurrent();
        const pieces = sliceLongParagraph(paragraph);
        chunks.push(...pieces);
        const last = pieces[pieces.length - 1] || '';
        current = safeOverlap > 0 ? last.slice(-safeOverlap) : '';
        continue;
      }
      const prefix = current.trim();
      const candidate = prefix ? `${prefix}\n\n${paragraph}` : paragraph;
      if (candidate.length <= maxChars) {
        current = candidate;
        continue;
      }
      if (prefix) chunks.push(prefix);
      const tail = safeOverlap > 0 && prefix ? prefix.slice(-safeOverlap) : '';
      const withTail = tail ? `${tail}\n\n${paragraph}` : paragraph;
      current = withTail.length <= maxChars ? withTail : paragraph;
    }

    appendCurrent();
    return chunks;
  }

  function buildChunks(docs = state.library.docs, notes = state.library.pastedNotes) {
    const entries = [];
    let order = 0;
    docs.forEach((doc) => {
      doc.pages.forEach((page, pageIndex) => {
        const pieces = splitText(page.text, 1400, 160);
        const baseLocation = page.location || `Page ${pageIndex + 1}`;
        pieces.forEach((text, pieceIndex) => {
          const location = pieces.length > 1 ? `${baseLocation}, part ${pieceIndex + 1}` : baseLocation;
          entries.push({
            order: order++, kind: 'doc', docId: doc.id, title: doc.title, location, text, pageIndex
          });
        });
      });
    });
    const trimmedNotes = String(notes || '').trim();
    if (trimmedNotes) {
      const pieces = splitText(trimmedNotes, 1400, 160);
      pieces.forEach((text, pieceIndex) => {
        const location = pieces.length > 1 ? `Personal note, part ${pieceIndex + 1}` : 'Personal note';
        entries.push({
          order: order++, kind: 'note', docId: 'personal-notes', title: 'Personal Notes', location, text
        });
      });
    }
    return entries;
  }

  function stem(word) {
    let w = String(word || '').toLowerCase().replace(/['’]s$/, '');
    if (w.length > 4 && w.endsWith('ies')) w = `${w.slice(0, -3)}y`;
    else if (w.length > 5 && w.endsWith('ing')) w = w.slice(0, -3);
    else if (w.length > 4 && w.endsWith('ed')) w = w.slice(0, -2);
    else if (w.length > 4 && w.endsWith('es')) w = w.slice(0, -2);
    else if (w.length > 3 && w.endsWith('s') && !w.endsWith('ss')) w = w.slice(0, -1);
    if (w.length > 3 && w.endsWith('e')) w = w.slice(0, -1);
    if (w.length > 3 && w[w.length - 1] === w[w.length - 2] && !'lsz'.includes(w[w.length - 1])) {
      w = w.slice(0, -1);
    }
    return w;
  }

  function searchTerms(text, limit = LIMITS.maxQueryTerms) {
    const seen = new Set();
    const terms = [];
    const tokens = String(text || '').toLowerCase().split(/[^\p{L}\p{N}]+/u);
    for (const raw of tokens) {
      if (!raw || raw.length > 64) continue;
      if (raw.length === 1 && !/\d/.test(raw)) continue;
      if (STOP_WORDS.has(raw)) continue;
      if (seen.has(raw)) continue;
      seen.add(raw);
      terms.push(raw);
      if (terms.length >= limit) break;
    }
    return terms;
  }

  function tokenizeWords(text) {
    return (String(text || '').match(/[\p{L}\p{N}]+/gu) || []).map((w) => w.toLowerCase());
  }

  function tokenMatches(tokenLower, termRaw, termStem) {
    if (tokenLower === termRaw) return true;
    const tokenStem = stem(tokenLower);
    if (tokenStem === termStem) return true;
    return termStem.length >= 3 && tokenStem.startsWith(termStem);
  }

  function retrieve(query, { limit = LIMITS.maxExcerpts, maxChars = LIMITS.maxReferenceChars } = {}) {
    const terms = searchTerms(query, LIMITS.maxQueryTerms);
    const index = buildChunks();
    if (!terms.length) {
      return { terms, hits: [], usedChars: 0, totalMatches: 0 };
    }
    const termInfo = terms.map((raw) => ({ raw, stemmed: stem(raw) }));
    const scored = [];
    for (const entry of index) {
      const textTokens = tokenizeWords(entry.text);
      const titleTokens = tokenizeWords(entry.title);
      let score = 0;
      for (const term of termInfo) {
        let titleHits = 0;
        let textHits = 0;
        for (const tok of titleTokens) if (tokenMatches(tok, term.raw, term.stemmed)) titleHits += 1;
        for (const tok of textTokens) if (tokenMatches(tok, term.raw, term.stemmed)) textHits += 1;
        if (titleHits || textHits) score += titleHits * 4 + textHits;
      }
      if (score > 0) scored.push({ ...entry, score });
    }
    scored.sort((a, b) => b.score - a.score || a.order - b.order);

    const hits = [];
    let usedChars = 0;
    for (const hit of scored) {
      if (hits.length >= limit) break;
      const room = maxChars - usedChars;
      if (room <= 0) break;
      let text = hit.text;
      if (text.length > room) {
        if (hits.length === 0) {
          text = text.slice(0, Math.max(0, room)).trim();
          if (!text) continue;
        } else {
          continue;
        }
      }
      const { order, pageIndex, ...publicHit } = hit;
      hits.push({ ...publicHit, text });
      usedChars += text.length;
    }
    return { terms, hits, usedChars, totalMatches: scored.length };
  }

  function snippetHTML(text, terms) {
    const clean = String(text || '').replace(/\s+/g, ' ').trim();
    const termInfo = terms.map((raw) => ({ raw, stemmed: stem(raw) }));
    const matches = (lower) => termInfo.some((t) => tokenMatches(lower, t.raw, t.stemmed));

    const renderRange = (start, end) => {
      const segment = clean.slice(start, end);
      const re = /[\p{L}\p{N}]+/gu;
      let result = '';
      let cursor = 0;
      let match;
      while ((match = re.exec(segment)) !== null) {
        result += esc(segment.slice(cursor, match.index));
        const raw = match[0];
        if (matches(raw.toLowerCase())) result += `<mark>${esc(raw)}</mark>`;
        else result += esc(raw);
        cursor = match.index + raw.length;
      }
      result += esc(segment.slice(cursor));
      return result;
    };

    if (clean.length <= 320) return renderRange(0, clean.length);
    const re = /[\p{L}\p{N}]+/gu;
    let match;
    let firstIndex = -1;
    while ((match = re.exec(clean)) !== null) {
      if (matches(match[0].toLowerCase())) {
        firstIndex = match.index;
        break;
      }
    }
    let start = firstIndex >= 0 ? Math.max(0, firstIndex - 100) : 0;
    if (start > 0) {
      const space = clean.indexOf(' ', start);
      if (space !== -1 && space < start + 18) start = space + 1;
    }
    let end = Math.min(clean.length, start + 300);
    if (firstIndex >= 0 && end < firstIndex + 60) end = Math.min(clean.length, firstIndex + 100);
    if (end - start < 240) start = Math.max(0, end - 240);
    return `${start > 0 ? '… ' : ''}${renderRange(start, end)}${end < clean.length ? ' …' : ''}`;
  }

  /* ---------- Event/state placeholders filled in below ---------- */
  const state = {
    view: 'setup',
    library: { docs: [], pastedNotes: '' },
    setup: null,
    preferredStartMode: 'grade',
    session: null,
    tutor: null,
    scratchpad: '',
    showScratchpad: false,
    overlay: null,
    pasteWarningTimer: null,
    summary: null,
    virtualOffset: 0,
    tickId: null,
    request: null,
    ui: {
      notesPreviewId: null,
      mobilePane: 'tutor',
      modelError: '',
      tutorError: ''
    },
    tour: null
  };

  function now() {
    return performance.now() + state.virtualOffset;
  }

  function freshSetup() {
    return {
      canvasConnected: true,
      canvasSyncedAt: 0,
      canvasError: '',
      canvasForm: { url: '', token: '' },
      durationMinutes: 50,
      provider: 'OpenAI',
      model: PROVIDERS.OpenAI.model,
      deepFocusEnabled: false,
      noteDraft: '',
      showNoteEditor: false,
      importFeedback: null,
      librarySearch: ''
    };
  }

  state.setup = freshSetup();
  const els = {
    viewRoot: null,
    overlayRoot: null,
    toastRoot: null
  };

  /* ---------- Shared UI helpers ---------- */

  function toast(message) {
    if (!els.toastRoot) return;
    els.toastRoot.innerHTML = '';
    const node = document.createElement('div');
    node.className = 'toast';
    node.innerHTML = `${icon('sparkles')}<span>${esc(message)}</span>`;
    els.toastRoot.appendChild(node);
    setTimeout(() => {
      node.classList.add('is-leaving');
      setTimeout(() => node.remove(), 240);
    }, 3200);
  }

  function hasMaterials() {
    return state.library.docs.length > 0 || state.library.pastedNotes.trim().length > 0;
  }

  function syncSubtitle() {
    if (!state.setup.canvasSyncedAt) return 'Sample Canvas · read-only demo data';
    const elapsed = Math.max(0, Math.floor((Date.now() - state.setup.canvasSyncedAt) / 1000));
    if (elapsed < 45) return 'Sample dashboard · synced just now';
    if (elapsed < 3600) return `Sample dashboard · synced ${Math.max(1, Math.floor(elapsed / 60))} min ago`;
    return 'Sample dashboard · synced recently';
  }

  function modelIdentifierError(raw, provider) {
    const model = String(raw || '').trim();
    if (!model) return 'Enter a non-empty model identifier.';
    if (model.length > 200) return 'The model identifier is too long.';
    if (/[\u0000-\u001F\u007F]/.test(model)) return 'The model identifier contains unsupported characters.';
    if (model.includes('..')) return 'The model identifier cannot contain \'..\'.';
    if (provider === 'Ollama') {
      if (model.includes('//') || model.endsWith('/')) {
        return 'Enter a valid Ollama model name, such as llama3.2 or library/llava.';
      }
      if (!/^[A-Za-z0-9][A-Za-z0-9._:/\-]*$/.test(model)) {
        return 'Ollama model names may contain letters, numbers, \'.\', \'_\', \':\', \'-\', and \'/\'.';
      }
      return null;
    }
    if (provider === 'Google Gemini' && model.includes('/')) {
      return 'Enter the bare Gemini model ID without a \'models/\' prefix or path.';
    }
    if (!/^[A-Za-z0-9][A-Za-z0-9._:\-]*$/.test(model)) {
      return 'The model identifier contains unsupported characters.';
    }
    return null;
  }

  /* ---------- Setup view ---------- */

  function providerNote(provider) {
    if (provider === 'Ollama') {
      return 'Demo only: the local scripted tutor answers for every provider and never sends a request. The Mac app would call Ollama at http://localhost:11434; a local model or server may still forward data to a third party.';
    }
    return `Demo only: the local scripted tutor answers for every provider and never sends a request. The Mac app would send relevant excerpts to ${provider} using your API key from Keychain.`;
  }

  function providerFootnote(provider) {
    if (provider === 'Ollama') {
      return 'Mac app with Ollama: requests go to http://localhost:11434. A local model or server may still forward data, so FocusLock does not promise local-only inference.';
    }
    return `Mac app with ${provider}: relevant library excerpts would be sent to ${provider}. This browser demo makes no network requests.`;
  }

  function renderCanvasHTML() {
    const s = state.setup;
    if (!s.canvasConnected) {
      return `
        <div class="app-card" id="canvas-card" data-testid="canvas-card">
          <div class="connect-head">
            <span class="canvas-avatar">${icon('grad')}</span>
            <div>
              <strong>Connect your Canvas account</strong>
              <p>See current grades, missing work, and upcoming deadlines from your school's Canvas. In this demo, connecting loads the bundled sample dashboard.</p>
            </div>
          </div>
          <form id="canvas-connect-form" data-form="canvas-connect" novalidate>
            <div class="form-grid">
              <div>
                <label class="field-label" for="canvas-url">Canvas address</label>
                <input class="text-input" id="canvas-url" data-input="canvas-url" data-testid="canvas-url" type="text" inputmode="url" placeholder="yourschool.instructure.com" value="${esc(s.canvasForm.url)}" autocomplete="off" spellcheck="false">
              </div>
              <div>
                <label class="field-label" for="canvas-token">API token</label>
                <input class="text-input" id="canvas-token" data-input="canvas-token" data-testid="canvas-token" type="password" placeholder="Demo token — never sent" value="${esc(s.canvasForm.token)}" autocomplete="off" spellcheck="false">
              </div>
            </div>
            ${s.canvasError ? `<p class="form-error" role="alert" data-testid="canvas-error">${icon('alert')}<span>${esc(s.canvasError)}</span></p>` : ''}
            <div class="form-actions">
              <button class="btn btn-primary btn-compact" type="submit" data-testid="canvas-connect-submit">${icon('grad')}<span>Connect sample Canvas</span></button>
            </div>
          </form>
          <p class="card-foot">Demo only: nothing is sent or stored. The Mac app requires HTTPS (except localhost), makes read-only GET requests, and keeps the token in Keychain as <code>canvas-token</code>.</p>
        </div>`;
    }

    const courses = [
      { name: 'Biology 201', code: 'BIOL-201 · Section 02', grade: '92% · A−', score: 92 },
      { name: 'Algebra II', code: 'MATH-210 · Period 3', grade: '87% · B+', score: 87 },
      { name: 'World History', code: 'HIST-104 · Period 5', grade: '94% · A', score: 94 }
    ];
    const upcoming = [
      { chip: 'TOMORROW', name: 'Quadratic Functions Quiz', detail: 'Algebra II · 9:00 AM · 40 pts' },
      { chip: 'FRI · 11:59 PM', name: 'Cell Division Lab Report', detail: 'Biology 201 · 60 pts' },
      { chip: 'NEXT MON', name: 'Primary Source Essay', detail: 'World History · 50 pts' }
    ];

    return `
      <div class="app-card" id="canvas-card" data-testid="canvas-card">
        <div class="canvas-top">
          <span class="canvas-avatar">${icon('grad')}</span>
          <div class="canvas-who">
            <strong>Demo Student</strong>
            <span id="canvas-sync-subtitle">${esc(syncSubtitle())}</span>
          </div>
          <div class="canvas-actions">
            <button class="icon-btn" type="button" data-action="canvas-sync" data-testid="canvas-sync" title="Sync sample Canvas" aria-label="Sync sample Canvas">${icon('refresh')}</button>
            <button class="btn btn-ghost btn-tiny" type="button" data-action="canvas-disconnect" data-testid="canvas-disconnect">Disconnect</button>
          </div>
        </div>
        <div class="canvas-divider"></div>
        <div class="missing-banner" data-testid="canvas-missing">
          ${icon('alert')}
          <div><strong>1 missing assignment</strong> <span>· Lab Safety Reflection · Biology 201</span></div>
        </div>
        <div class="course-list" aria-label="Courses and grades">
          ${courses.map((course) => `
            <div class="course-row">
              <div class="course-name"><strong>${esc(course.name)}</strong><span>${esc(course.code)}</span></div>
              <span class="course-bar" aria-hidden="true"><i style="--v: ${course.score}%"></i></span>
              <span class="course-grade ${course.score < 70 ? 'is-warn' : ''}">${esc(course.grade)}</span>
            </div>`).join('')}
        </div>
        <span class="section-caption canvas-subhead">Upcoming</span>
        <div class="upcoming-list">
          ${upcoming.map((item) => `
            <div class="upcoming-row">
              <span class="due-chip">${esc(item.chip)}</span>
              <div class="upcoming-info"><strong>${esc(item.name)}</strong><span>${esc(item.detail)}</span></div>
            </div>`).join('')}
        </div>
        <p class="card-foot">Sample dashboard for the browser demo. The Mac app syncs only when you press Sync, uses read-only GET requests, and keeps the Canvas token in Keychain. Canvas data is never added to tutor prompts.</p>
      </div>`;
  }

  function renderImportFeedbackHTML() {
    const feedback = state.setup.importFeedback;
    if (!feedback) return '';
    const danger = feedback.tone === 'danger';
    return `<p class="import-feedback ${danger ? 'is-danger' : ''}" data-testid="import-feedback" role="status">${icon(danger ? 'alert' : 'info')}<span>${esc(feedback.text)}</span></p>`;
  }

  function renderNoteEditorHTML() {
    return `
      <div class="note-editor" data-testid="note-editor">
        <label class="field-label" for="note-draft">Paste or write a personal note</label>
        <textarea class="text-area" id="note-draft" data-input="note-draft" data-testid="notes-input" rows="5" maxlength="${DEMO_NOTE_LIMIT}" placeholder="Paste class notes here — they stay in this browser, are searchable, and can be quoted by the tutor.">${esc(state.setup.noteDraft)}</textarea>
        <div class="note-editor-actions">
          <span class="field-note">Saved in this browser only · searchable · included in retrieval</span>
          <button class="text-link" type="button" data-action="cancel-note-editor" data-testid="cancel-note-btn">Cancel</button>
          <button class="btn btn-primary btn-compact" type="button" data-action="save-note" data-testid="save-note-btn">Save note</button>
        </div>
      </div>`;
  }

  function renderSavedLibraryHTML() {
    const lib = state.library;
    const hasNote = Boolean(lib.pastedNotes.trim());
    const rows = [];

    lib.docs.forEach((doc) => {
      const chunkCount = buildChunks([doc], '').length;
      rows.push(`
        <div class="doc-row" data-testid="doc-row" data-doc-id="${esc(doc.id)}">
          <span class="doc-icon">${icon('doc')}</span>
          <div class="doc-info">
            <div class="doc-title" title="${esc(doc.title)}">${esc(doc.title)}</div>
            <div class="doc-meta">${esc(doc.format)} · ${formatNumber(docCharCount(doc))} characters · ${plural(chunkCount, 'chunk')}</div>
          </div>
          ${doc.isSample ? '<span class="doc-badge">Sample</span>' : `<span class="doc-badge">${esc(doc.format)}</span>`}
          <button class="icon-btn" type="button" data-action="remove-doc" data-id="${esc(doc.id)}" data-testid="remove-doc" aria-label="Remove ${esc(doc.title)} from your library" title="Remove ${esc(doc.title)}">${icon('x')}</button>
        </div>`);
    });

    if (hasNote) {
      rows.push(`
        <div class="doc-row" data-testid="note-row">
          <span class="doc-icon is-note">${icon('pencil')}</span>
          <div class="doc-info">
            <div class="doc-title">Personal note</div>
            <div class="doc-meta">NOTE · ${formatNumber(lib.pastedNotes.length)} characters · included in retrieval</div>
          </div>
          <span class="doc-badge">Note</span>
          <button class="icon-btn" type="button" data-action="edit-note" data-testid="edit-note-btn" aria-label="Edit personal note" title="Edit personal note">${icon('pencil')}</button>
          <button class="icon-btn" type="button" data-action="remove-note" data-testid="remove-note-btn" aria-label="Remove personal note" title="Remove personal note">${icon('x')}</button>
        </div>`);
    }

    return rows.length
      ? rows.join('')
      : '<p class="notes-empty" data-testid="library-empty">No study materials yet. Add a text file, add a sample file, or paste a personal note to unlock Start.</p>';
  }

  function renderSearchResultsHTML() {
    const query = state.setup.librarySearch;
    if (!query.trim()) {
      return '<p class="search-hint">Search the sample library with a keyword or full question — try “chromosomes,” “vertex form,” “Calvin cycle,” or “retrieval practice.” Common words are ignored and title matches get a 4× weight across 1,400-character chunks.</p>';
    }
    const result = retrieve(query, { limit: 3, maxChars: LIMITS.maxReferenceChars });
    if (!result.terms.length) {
      return '<p class="search-empty" data-testid="search-empty">No searchable terms in that query — common words like “why,” “the,” and “does” are ignored. Try a topic word or a number.</p>';
    }
    if (!result.hits.length) {
      return `<p class="search-empty" data-testid="search-empty">No excerpts matched “${esc(query.trim())}”. Try fewer or different keywords, or add a note.</p>`;
    }
    return `
      <div class="search-meta">
        <span class="pill pill-accent">Top ${plural(result.hits.length, 'excerpt')}</span>
        <span class="pill">Query terms: ${result.terms.map(esc).join(' / ')}</span>
        <span class="pill">${formatNumber(result.usedChars)} / ${formatNumber(LIMITS.maxReferenceChars)} chars</span>
      </div>
      <ol class="search-results-list">
        ${result.hits.map((hit) => `
          <li class="search-result" data-testid="search-result">
            <div class="result-title">${esc(hit.title)}</div>
            <div class="result-loc">[Source: ${esc(hit.title)}, ${esc(hit.location)}]</div>
            <p>${snippetHTML(hit.text, result.terms)}</p>
          </li>`).join('')}
      </ol>
      <p class="search-foot">Local ranking over ${plural(result.totalMatches, 'matching chunk')} · title matches weigh 4×. The tutor receives at most ${LIMITS.maxExcerpts} excerpts inside ${formatNumber(LIMITS.maxReferenceChars)} characters.</p>`;
  }

  function renderLibraryHTML() {
    const lib = state.library;
    const s = state.setup;
    const hasNote = Boolean(lib.pastedNotes.trim());
    const extrasLeft = EXTRA_SAMPLE_DOCS.filter((extra) => !lib.docs.some((doc) => doc.id === extra.id)).length;
    const fileChunks = buildChunks(lib.docs, '').length;
    const countLine = `${plural(lib.docs.length, 'file')}${lib.docs.length ? ` · ${plural(fileChunks, 'chunk')}` : ''}${hasNote ? ' · 1 note' : ''}`;
    const noteButtonLabel = s.showNoteEditor ? 'Hide note editor' : hasNote ? 'Edit pasted note' : 'Paste notes';
    return `
      <div class="dropzone" id="library-dropzone" data-testid="library-dropzone">
        ${icon('book')}
        <strong>Drop text files here</strong>
        <span class="dropzone-desc">Browser demo reads .txt, .md, .csv, .tsv, and .html up to 2 MB. The Mac app also imports PDF, Word, PowerPoint, Excel, RTF, and whole folders.</span>
        <div class="dropzone-actions">
          <button class="btn btn-secondary" type="button" data-action="pick-files" data-testid="add-files-btn">Add files</button>
          <button class="btn btn-secondary" type="button" data-action="add-sample-file" data-testid="add-sample-file" ${extrasLeft ? '' : 'disabled'}>${extrasLeft ? 'Add sample file' : 'All samples added'}</button>
          <button class="btn btn-secondary" type="button" data-action="toggle-note-editor" data-testid="toggle-paste-notes" aria-expanded="${s.showNoteEditor ? 'true' : 'false'}">${esc(noteButtonLabel)}</button>
        </div>
        <input type="file" id="library-file-input" data-change="library-files" data-testid="library-file-input" accept=".txt,.md,.markdown,.csv,.tsv,.html,.htm,text/plain,text/markdown,text/csv,text/html" multiple hidden>
      </div>
      ${renderImportFeedbackHTML()}
      ${s.showNoteEditor ? renderNoteEditorHTML() : ''}
      <div class="saved-head">
        <strong>Saved library</strong>
        <span data-testid="library-count">${esc(countLine)}</span>
      </div>
      <div class="doc-list" data-testid="library-doc-list">${renderSavedLibraryHTML()}</div>
      <div class="library-footer-links">
        <span class="field-note">Stored in this browser only. Removed files disappear from search and retrieval.</span>
        <button class="text-link" type="button" data-action="restore-samples" data-testid="restore-library-btn">Restore samples</button>
      </div>
      <div class="search-panel" id="library-search-panel">
        <label class="sr-only" for="library-search">Search the study library</label>
        <div class="search-field">
          ${icon('search')}
          <input id="library-search" data-input="library-search" data-testid="library-search" type="text" inputmode="search" placeholder="Search the library — e.g. why do chromosomes condense?" value="${esc(s.librarySearch)}" autocomplete="off" spellcheck="false">
        </div>
        <div id="library-search-results" data-testid="library-search-results" aria-live="polite">${renderSearchResultsHTML()}</div>
      </div>`;
  }

  function renderDurationHTML() {
    const s = state.setup;
    const presets = [25, 50, 90, 120];
    return `
      <div class="duration-presets" role="group" aria-label="Session length presets">
        ${presets.map((minutes) => `
          <button class="duration-btn" type="button" data-action="duration-preset" data-minutes="${minutes}" data-testid="duration-preset-${minutes}" aria-pressed="${s.durationMinutes === minutes ? 'true' : 'false'}">${minutes} min</button>`).join('')}
      </div>
      <div class="custom-duration-row">
        <label class="custom-duration-label" for="duration-custom">Custom duration</label>
        <div class="stepper">
          <button type="button" data-action="duration-step" data-step="-1" aria-label="Decrease duration by one minute">${icon('minus')}</button>
          <input id="duration-custom" data-change="duration-custom" data-testid="duration-custom" type="number" inputmode="numeric" min="1" max="240" value="${s.durationMinutes}" aria-label="Custom session length in minutes">
          <span class="stepper-suffix" aria-hidden="true">min</span>
          <button type="button" data-action="duration-step" data-step="1" aria-label="Increase duration by one minute">${icon('plus')}</button>
        </div>
      </div>`;
  }

  function renderProviderHTML() {
    const s = state.setup;
    const info = PROVIDERS[s.provider] || PROVIDERS.OpenAI;
    return `
      <div class="app-card" data-testid="provider-card">
        <div class="provider-row">
          <div class="select-wrap">
            <label class="sr-only" for="provider-select">AI provider</label>
            <select id="provider-select" class="select-input" data-change="provider" data-testid="provider-select">
              ${Object.keys(PROVIDERS).map((name) => `<option value="${esc(name)}" ${name === s.provider ? 'selected' : ''}>${esc(name)}</option>`).join('')}
            </select>
            ${icon('chevron')}
          </div>
          <div>
            <label class="sr-only" for="model-input">Model ID</label>
            <input id="model-input" class="text-input mono-input" data-input="model" data-testid="model-input" type="text" value="${esc(s.model)}" maxlength="200" autocomplete="off" spellcheck="false" placeholder="Model ID">
          </div>
          <span class="key-chip">${icon('key')}<span>${s.provider === 'Ollama' ? 'localhost in the Mac app' : `${esc(info.key)} in the Mac app`}</span></span>
        </div>
        ${state.ui.modelError ? `<p class="form-error" id="model-error" data-testid="model-error" role="alert">${icon('alert')}<span>${esc(state.ui.modelError)}</span></p>` : ''}
        <p class="provider-note" id="provider-note">${esc(providerNote(s.provider))}</p>
      </div>`;
  }

  function renderRailHTML() {
    const steps = [
      { target: 'canvas', num: '01', title: 'Canvas', sub: 'Sample grades, missing work, deadlines' },
      { target: 'library', num: '02', title: 'Study library', sub: 'Search, add a file, save a note' },
      { target: 'tutor', num: '03', title: 'AI tutor modes', sub: 'Open in the workspace after you press Start' },
      { target: 'deepfocus', num: '04', title: 'Deep Focus', sub: 'Turn it on, then test the slow exit' },
      { target: 'start', num: '05', title: 'Workspace', sub: 'Timer, shortcuts, quiz, session summary' }
    ];
    return `
      <aside class="demo-rail" aria-label="Demo tour and tips">
        <div class="rail-card">
          <div class="rail-kicker">
            <span class="section-caption">Demo tour</span>
            <span class="rail-live"><i></i>Local simulation</span>
          </div>
          <h2>Try the whole study loop.</h2>
          <p>This tab simulates the Mac app with a sample Canvas dashboard, bundled study documents, a sample worksheet, and a scripted tutor. No account, key, or network request is needed.</p>
          <div class="tour-list">
            ${steps.map((step) => `
              <button class="tour-link ${state.tour === step.target ? 'is-active' : ''}" type="button" data-action="tour-jump" data-target="${step.target}" data-testid="tour-${step.target}">
                <span class="tour-num">${step.num}</span>
                <span class="tour-copy"><strong>${esc(step.title)}</strong><small>${esc(step.sub)}</small></span>
                ${icon('arrow-right')}
              </button>`).join('')}
          </div>
          <div class="rail-tips">
            <span><strong>Library edits</strong> save in this browser only.</span>
            <span><strong>Shortcuts:</strong> <kbd>⌘↩</kbd> start · <kbd>⌘1</kbd>–<kbd>⌘4</kbd> tutor modes · <kbd>⌘J</kbd> quick capture.</span>
            <span><strong>Emergency recovery:</strong> <kbd>⌃⇧⌘L</kbd> ends any session immediately.</span>
            <span><strong>Reset demo</strong> (top right) clears everything, even mid-session.</span>
          </div>
        </div>
        <div class="rail-links">
          <a href="index.html">← Product site</a>
          <a href="https://github.com/Sollama123/FocusLockAI" target="_blank" rel="noopener">Source on GitHub ${icon('external')}</a>
        </div>
      </aside>`;
  }

  function setupHTML() {
    const s = state.setup;
    const ready = hasMaterials();
    const deep = s.deepFocusEnabled;
    return `
      <div class="setup-layout" data-testid="setup-view">
        <div class="setup-main">
          <div class="setup-heading">
            <div>
              <p class="eyebrow">New focus session</p>
              <h1>What are we studying today?</h1>
              <p class="setup-sub">Build a quiet space for deliberate practice.</p>
            </div>
            <span class="pill pill-accent">Sample workspace</span>
          </div>

          <section class="setup-section" id="canvas-section" aria-labelledby="canvas-caption">
            <div class="section-label-row">
              <span class="section-caption" id="canvas-caption">Canvas</span>
              <span class="section-aside">Sample · read-only</span>
            </div>
            ${renderCanvasHTML()}
          </section>

          <section class="setup-section" id="library-section" aria-labelledby="library-caption">
            <div class="section-label-row">
              <span class="section-caption" id="library-caption">Study library</span>
              <span class="section-aside">Indexed locally in this tab</span>
            </div>
            ${renderLibraryHTML()}
          </section>

          <section class="setup-section" id="duration-section" aria-labelledby="duration-caption">
            <div class="section-label-row">
              <span class="section-caption" id="duration-caption">Session length</span>
              <span class="section-aside">${s.durationMinutes} min planned</span>
            </div>
            ${renderDurationHTML()}
          </section>

          <section class="setup-section" id="provider-section" aria-labelledby="provider-caption">
            <div class="section-label-row">
              <span class="section-caption" id="provider-caption">AI tutor</span>
              <span class="section-aside">Demo runs locally</span>
            </div>
            ${renderProviderHTML()}
          </section>

          <section class="setup-section" id="deepfocus-section" aria-labelledby="deepfocus-caption">
            <div class="section-label-row">
              <span class="section-caption" id="deepfocus-caption">Deep Focus</span>
              <span class="section-aside">Opt-in · off by default</span>
            </div>
            <div class="app-card deep-card ${deep ? 'is-on' : ''}" id="deep-focus-card" data-testid="deep-focus-card">
              <div class="deep-row">
                <span class="deep-icon">${icon('shield-lock')}</span>
                <div class="deep-copy">
                  <strong>Hard-to-exit focus session</strong>
                  <span>Optional for this session. Off by default.</span>
                </div>
                <label class="switch" title="Enable Deep Focus for this session">
                  <input type="checkbox" data-change="deep-focus" data-testid="deep-focus-toggle" aria-label="Deep Focus" ${deep ? 'checked' : ''}>
                  <span class="switch-track"><span class="switch-thumb"></span></span>
                </label>
              </div>
              <div class="deep-details" id="deep-focus-details" data-testid="deep-focus-details" ${deep ? '' : 'hidden'}>
                <div class="deep-detail">${icon('timer')}<span>Wait out a 2½-minute cool-down before the exit steps appear.</span></div>
                <div class="deep-detail">${icon('pencil')}<span>Write a reflection of at least 25 words after the cool-down.</span></div>
                <div class="deep-detail">${icon('keyboard')}<span>Type a 343-character passage exactly. Paste is blocked in both fields.</span></div>
                <p class="deep-warning">Applies only to the next session. Emergency recovery ⌃⇧⌘L still ends a session immediately, and Force Quit or shutdown is never blocked. This is deliberate friction, not a security boundary.</p>
              </div>
            </div>
          </section>

          <div class="start-block" id="start-section">
            <button class="btn btn-primary start-btn" id="start-session-btn" type="button" data-action="start-session" data-testid="start-session-btn" ${ready ? '' : 'disabled'}>
              ${icon(deep ? 'shield-lock' : 'lock')}<span>${deep ? 'Start Deep Focus Session' : 'Start Focus Session'}</span>
            </button>
            <p class="start-warning" id="start-deep-warning" ${deep ? '' : 'hidden'}>Deep Focus is on for this session: ending early takes a cool-down, a written reflection, and typing a passage exactly.</p>
            <p class="start-hint ${ready ? '' : 'is-danger'}" id="start-hint" data-testid="start-hint">${ready ? 'Starts a local simulated workspace. Your timer, tutor, and library choices stay in this tab.' : 'Add study materials first — add a file, sample file, or personal note.'}</p>
            <p class="start-footnote" id="start-provider-footnote">${esc(providerFootnote(s.provider))}</p>
            <p class="start-footnote">Emergency recovery (while FocusLock is active): <kbd>⌃⇧⌘L</kbd></p>
          </div>
        </div>
        ${renderRailHTML()}
      </div>`;
  }

  function renderSetup() {
    state.view = 'setup';
    document.body.dataset.view = 'setup';
    els.viewRoot.inert = false;
    els.overlayRoot.innerHTML = '';
    els.viewRoot.innerHTML = setupHTML();
  }

  function rerenderSetupKeepScroll() {
    const y = window.scrollY;
    els.viewRoot.innerHTML = setupHTML();
    window.scrollTo(0, y);
  }

  function syncDeepFocusSetupUI() {
    const on = Boolean(state.setup.deepFocusEnabled);
    const details = $('#deep-focus-details');
    const card = $('#deep-focus-card');
    const btn = $('#start-session-btn');
    const warning = $('#start-deep-warning');
    if (details) details.hidden = !on;
    if (card) card.classList.toggle('is-on', on);
    if (btn) btn.innerHTML = `${icon(on ? 'shield-lock' : 'lock')}<span>${on ? 'Start Deep Focus Session' : 'Start Focus Session'}</span>`;
    if (warning) warning.hidden = !on;
  }

  function isValidCanvasHost(input) {
    const trimmed = String(input || '').trim();
    if (!trimmed || trimmed.length > 200 || /\s/.test(trimmed)) return false;
    let parsed;
    try {
      parsed = new URL(trimmed.includes('://') ? trimmed : `https://${trimmed}`);
    } catch {
      return false;
    }
    const scheme = parsed.protocol.replace(':', '').toLowerCase();
    const host = parsed.hostname.toLowerCase();
    if (parsed.username || parsed.password || parsed.search || parsed.hash) return false;
    const local = host === 'localhost' || host === '127.0.0.1';
    if (!(scheme === 'https' || (local && scheme === 'http'))) return false;
    if (!/^[a-z0-9.-]+$/.test(host)) return false;
    if (host.startsWith('.') || host.endsWith('.') || host.includes('..')) return false;
    if (!local && !host.includes('.')) return false;
    return true;
  }

  /* ---------- Library mutations ---------- */

  function libraryChanged(message, tone = 'ok', toastMessage = '') {
    persistDocs();
    persistNotes();
    if (message) state.setup.importFeedback = { text: message, tone };
    if (state.ui.notesPreviewId && !state.library.docs.some((d) => d.id === state.ui.notesPreviewId)) {
      state.ui.notesPreviewId = null;
    }
    rerenderSetupKeepScroll();
    if (toastMessage) toast(toastMessage);
  }

  function htmlFileToText(html) {
    try {
      const parsed = new DOMParser().parseFromString(html, 'text/html');
      parsed.querySelectorAll('script, style, noscript, template').forEach((node) => node.remove());
      parsed.querySelectorAll('p, div, li, tr, h1, h2, h3, h4, h5, h6, br, section, article').forEach((node) => {
        node.append('\n');
      });
      return parsed.body ? parsed.body.textContent || '' : '';
    } catch {
      return '';
    }
  }

  function normalizeExtractedText(text) {
    return String(text || '')
      .replace(/\r\n?/g, '\n')
      .replace(/\u00A0/g, ' ')
      .replace(/[ \t]+\n/g, '\n')
      .replace(/[ \t]{2,}/g, ' ')
      .replace(/\n{3,}/g, '\n\n')
      .trim();
  }

  async function processLibraryFiles(fileList) {
    const files = Array.from(fileList || []);
    if (!files.length) return;
    const allowed = new Set(['txt', 'md', 'markdown', 'csv', 'tsv', 'html', 'htm']);
    const added = [];
    const skipped = [];

    for (const file of files) {
      const ext = (String(file.name || '').split('.').pop() || '').toLowerCase();
      if (!allowed.has(ext)) {
        skipped.push(`${file.name} (browser demo reads plain-text formats only)`);
        continue;
      }
      if (file.size > DEMO_FILE_LIMIT_BYTES) {
        skipped.push(`${file.name} (over the 2 MB demo cap)`);
        continue;
      }
      let text = '';
      try {
        text = await file.text();
      } catch {
        skipped.push(`${file.name} (could not be read)`);
        continue;
      }
      if (ext === 'html' || ext === 'htm') text = htmlFileToText(text);
      text = normalizeExtractedText(text);
      if (!text) {
        skipped.push(`${file.name} (no readable text found)`);
        continue;
      }
      const title = String(file.name).replace(/\.[^.]+$/, '').trim() || String(file.name);
      if (state.library.docs.some((doc) => doc.title === title && docText(doc) === text)) {
        skipped.push(`${file.name} (already in your library)`);
        continue;
      }
      const format = ext === 'markdown' ? 'MD' : ext.toUpperCase();
      state.library.docs.push({
        id: `file-${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 7)}`,
        title,
        format,
        isSample: false,
        pages: [{ location: 'Document', text }]
      });
      added.push(title);
    }

    if (!added.length && !skipped.length) return;
    const parts = [];
    if (added.length) parts.push(`Added ${added.map((t) => `“${t}”`).join(', ')} to your library.`);
    if (skipped.length) parts.push(`Skipped ${skipped.join('; ')}.`);
    const tone = added.length ? 'ok' : 'danger';
    libraryChanged(parts.join(' '), tone, added.length ? `Added ${plural(added.length, 'file')} to your library.` : '');
  }

  function addExtraSampleDoc() {
    const extra = EXTRA_SAMPLE_DOCS.find((doc) => !state.library.docs.some((existing) => existing.id === doc.id));
    if (!extra) {
      toast('All optional sample files are already in the library.');
      return;
    }
    state.library.docs.push(cloneDoc(extra));
    libraryChanged(`Added “${extra.title}” from the optional sample set.`, 'ok', `Added “${extra.title}”.`);
  }

  function removeDocById(id) {
    const doc = state.library.docs.find((d) => d.id === id);
    if (!doc) return;
    state.library.docs = state.library.docs.filter((d) => d.id !== id);
    if (state.ui.notesPreviewId === id) state.ui.notesPreviewId = null;
    libraryChanged(`Removed “${doc.title}” from your library.`, 'plain', `Removed “${doc.title}”.`);
  }

  function restoreSampleLibrary() {
    state.library.docs = SAMPLE_DOCS.map(cloneDoc);
    state.library.pastedNotes = '';
    state.setup.librarySearch = '';
    state.setup.showNoteEditor = false;
    state.setup.noteDraft = '';
    state.setup.importFeedback = { text: 'Restored the four bundled sample documents and removed your personal note.', tone: 'ok' };
    state.ui.notesPreviewId = null;
    persistDocs();
    persistNotes();
    rerenderSetupKeepScroll();
    toast('Sample library restored.');
  }

  function openNoteEditor() {
    state.setup.showNoteEditor = true;
    state.setup.noteDraft = state.library.pastedNotes || '';
    rerenderSetupKeepScroll();
    const field = $('#note-draft');
    if (field) {
      field.focus({ preventScroll: true });
      field.setSelectionRange(field.value.length, field.value.length);
    }
  }

  function closeNoteEditor() {
    state.setup.showNoteEditor = false;
    state.setup.noteDraft = '';
    rerenderSetupKeepScroll();
  }

  function saveNoteFromEditor() {
    const value = String(state.setup.noteDraft || '').trim().slice(0, DEMO_NOTE_LIMIT);
    if (!value) {
      state.setup.importFeedback = { text: 'Write or paste a note before saving.', tone: 'danger' };
      rerenderSetupKeepScroll();
      return;
    }
    state.library.pastedNotes = value;
    state.setup.showNoteEditor = false;
    state.setup.noteDraft = '';
    libraryChanged('Personal note saved in this browser. It is now searchable and available to retrieval.', 'ok', 'Personal note saved.');
  }

  function removePersonalNote() {
    if (!state.library.pastedNotes.trim()) return;
    state.library.pastedNotes = '';
    state.setup.showNoteEditor = false;
    state.setup.noteDraft = '';
    libraryChanged('Removed your personal note from the library.', 'plain', 'Personal note removed.');
  }

  /* ---------- Start session + workspace shell ---------- */

  function availableQuizQuestions() {
    const docIds = new Set(state.library.docs.map((d) => d.id));
    return QUIZ_BANK.filter((q) => docIds.has(q.docId));
  }

  function createTutorState(preferredMode) {
    const modes = {};
    MODE_ORDER.forEach((id) => {
      modes[id] = { messages: [], draft: '', image: null, thinking: false, streamText: '' };
    });
    Object.assign(modes.quiz, { question: null, selected: null, confidence: 0, currentRecord: null });
    const startMode = MODE_ORDER.includes(preferredMode) ? preferredMode : 'grade';
    return { activeMode: startMode, modes };
  }

  function startSession(preferredMode = 'grade') {
    if (state.view === 'workspace' && state.session) return;
    const s = state.setup;
    if (!hasMaterials()) {
      toast('Add study materials first.');
      return;
    }
    const modelError = modelIdentifierError(s.model, s.provider);
    if (modelError) {
      state.ui.modelError = modelError;
      state.setup.librarySearch = state.setup.librarySearch || '';
      rerenderSetupKeepScroll();
      const input = $('#model-input');
      if (input) {
        input.scrollIntoView({ block: 'center', behavior: 'smooth' });
        input.focus({ preventScroll: true });
      }
      return;
    }

    const quizIds = shuffle(availableQuizQuestions().map((q) => q.id));
    const start = now();
    state.session = {
      startedAt: start,
      startedAtWall: Date.now(),
      plannedSeconds: Math.round(s.durationMinutes * 60),
      deepFocus: Boolean(s.deepFocusEnabled),
      provider: s.provider,
      model: s.model.trim(),
      usage: { input: 0, output: 0 },
      stats: { quizTotal: 0, quizCorrect: 0, tutorTurns: 0, workChecks: 0 },
      quizRecords: [],
      quizDeck: quizIds,
      quizPos: 0,
      lastQuizId: null,
      completed: false,
      endReason: null,
      focusedSeconds: 0
    };
    state.tutor = createTutorState(preferredMode);
    state.view = 'workspace';
    state.scratchpad = '';
    state.showScratchpad = false;
    state.ui.notesPreviewId = null;
    state.ui.mobilePane = 'tutor';
    state.ui.modelError = '';
    state.ui.tutorError = '';
    state.request = null;
    state.overlay = null;
    state.summary = null;
    els.overlayRoot.innerHTML = '';
    els.viewRoot.inert = false;
    if (state.pasteWarningTimer) clearTimeout(state.pasteWarningTimer);

    document.body.dataset.view = 'workspace';
    els.viewRoot.innerHTML = workspaceHTML();
    els.overlayRoot.innerHTML = '';
    renderTutor({ scroll: 'top' });
    updateHUDUsage();
    startTick();
    tick();
    window.scrollTo(0, 0);
  }

  function usageLabelNow() {
    if (!state.session) return 'No token estimate yet';
    const { input, output } = state.session.usage;
    if (state.session.provider === 'Ollama') {
      return `~${input + output} tokens · Ollama (localhost)`;
    }
    if (input <= 0 && output <= 0) return 'No token estimate yet';
    return `~${input} in / ~${output} out tokens`;
  }

  function workspaceHTML() {
    const s = state.session;
    return `
      <div class="workspace-view" data-testid="workspace-view">
        <div class="hud" aria-label="Focus session status">
          <div class="hud-progress" role="progressbar" aria-label="Session progress" aria-valuemin="0" aria-valuemax="100" aria-valuenow="0" id="hud-progress"><i id="hud-progress-fill"></i></div>
          <div class="hud-row">
            <div class="hud-left">
              <span class="brand hud-brand" aria-label="FocusLock AI">
                ${icon('scope', 'brand-mark')}
                <span class="brand-name">FocusLock</span>
                <span class="brand-ai">AI</span>
              </span>
              <span class="hud-divider" aria-hidden="true"></span>
              <span class="hud-timer-wrap">
                <span class="hud-dot" aria-hidden="true"></span>
                <span class="hud-time" id="hud-time" data-testid="hud-time" aria-label="Time remaining">${formatClock(s.plannedSeconds)}</span>
              </span>
            </div>
            <div class="hud-right">
              ${s.deepFocus ? `<span class="hud-deep-pill" data-testid="hud-deep-pill" title="Ending early requires a cool-down, a reflection, and typing a passage exactly. Emergency recovery: ⌃⇧⌘L.">${icon('shield-lock')}<span>Deep Focus</span></span>` : ''}
              <span class="hud-model" data-testid="hud-model" title="Provider and model for this demo session">${icon('sparkles')}<span>${esc(s.model)}</span></span>
              <span class="hud-usage" id="hud-usage" data-testid="hud-usage" title="Approximate token usage only. This is not a billing record.">${esc(usageLabelNow())}</span>
              <button class="icon-btn" type="button" data-action="toggle-scratchpad" data-testid="scratchpad-toggle" aria-label="Quick capture (⌘J)" aria-expanded="false" title="Quick capture · ⌘J">${icon('pencil')}</button>
              <button class="hud-exit" type="button" data-action="request-exit" data-testid="exit-session-btn" title="Ask to leave this focus session">${icon('arrow-right')}<span>Exit</span></button>
            </div>
          </div>
        </div>

        <div class="mobile-pane-switch" role="group" aria-label="Workspace panes">
          <button type="button" data-action="mobile-pane" data-pane="notes" data-testid="pane-notes-btn" aria-pressed="false">Reference notes</button>
          <button type="button" data-action="mobile-pane" data-pane="tutor" data-testid="pane-tutor-btn" aria-pressed="true">AI tutor</button>
        </div>

        <div class="workspace-split" id="workspace-split" data-testid="workspace-split" data-mobile-pane="tutor">
          <section class="notes-pane" id="notes-pane" data-testid="notes-pane" data-recall="${state.tutor.activeMode === 'feynman' ? 'true' : 'false'}" aria-label="Reference notes">
            <div class="pane-head">
              <span class="section-caption">Reference notes</span>
              <span class="pane-meta" data-testid="notes-char-count" id="notes-char-count">${formatNumber(referenceCharCount())} characters</span>
            </div>
            <div class="notes-scroll" id="notes-scroll">
              <div class="notes-inner" id="notes-content">${renderNotesContentHTML()}</div>
              <div class="recall-cover" data-testid="recall-cover" id="recall-cover" hidden>
                <span class="recall-icon">${icon('brain')}</span>
                <strong>Trust your memory.</strong>
                <span>Your notes are hidden during recall.</span>
              </div>
            </div>
            <div class="pane-foot">
              <span>${icon('cursor')} Select a passage to explain</span>
              <span><kbd>⌘E</kbd></span>
            </div>
          </section>

          <section class="tutor-pane" id="tutor-pane" data-testid="tutor-pane" aria-label="AI study partner">
            <div class="tutor-head">
              <span class="section-caption">AI study partner</span>
              <div class="tutor-head-right">
                <span class="tutor-local" title="Scripted answers run locally in this browser; no AI provider is contacted.">Local scripted tutor</span>
                <span class="tutor-status" id="tutor-status" hidden></span>
              </div>
            </div>
            <div class="tutor-tabs" id="tutor-tabs" role="tablist" aria-label="Tutor modes"></div>
            <div class="tutor-scroll" id="tutor-scroll" data-testid="tutor-scroll">
              <div class="tutor-body" id="tutor-body" data-testid="tutor-body"></div>
            </div>
            <div class="composer-wrap" id="tutor-composer"></div>
          </section>
        </div>

        <aside class="scratchpad" id="scratchpad-panel" data-testid="scratchpad-panel" aria-label="Quick capture" hidden>
          <div class="scratchpad-head">
            ${icon('pencil')}
            <strong>Quick capture</strong>
            <span class="scratchpad-kbd">⌘J</span>
            <button class="icon-btn" type="button" data-action="close-scratchpad" data-testid="scratchpad-close" aria-label="Close quick capture">${icon('x')}</button>
          </div>
          <textarea id="scratchpad-input" data-input="scratchpad" data-testid="scratchpad-input" maxlength="8000" placeholder="Jot a thought, a question, or the next small step…" aria-label="Quick capture notes">${esc(state.scratchpad)}</textarea>
          <p class="scratchpad-note">Kept locally for this session and included in the session summary.</p>
        </aside>
      </div>`;
  }

  function referenceCharCount() {
    return state.library.docs.reduce((sum, doc) => sum + docCharCount(doc), 0) + state.library.pastedNotes.length;
  }

  function renderNotesContentHTML() {
    const lib = state.library;
    const docs = lib.docs;
    const previewId = state.ui.notesPreviewId;
    const items = docs.map((doc) => {
      const open = previewId === doc.id;
      return `
        <li class="note-doc-item">
          <button class="note-doc-toggle" type="button" data-action="toggle-doc-preview" data-id="${esc(doc.id)}" aria-expanded="${open ? 'true' : 'false'}" title="${open ? 'Hide preview' : `Preview ${esc(doc.title)}`}">
            <span class="doc-bullet" aria-hidden="true"></span>
            <span class="doc-name">${esc(doc.title)}</span>
            <span class="doc-count">${formatNumber(docCharCount(doc))} ch</span>
            ${icon('chevron', 'chev')}
          </button>
          ${open ? `<div class="note-doc-preview" data-testid="note-doc-preview">${esc(docText(doc))}</div>` : ''}
        </li>`;
    }).join('');

    return `
      <div class="notes-doc" data-testid="reference-notes">
        <h2>Study Library</h2>
        <p class="notes-lead">${docs.length ? `${plural(docs.length, 'document')} saved. The tutor retrieves relevant excerpts from these files.` : 'No library documents are saved. Add files or a note in Setup.'}</p>
        ${docs.length ? `<ul class="notes-doc-list">${items}</ul>` : ''}
        ${lib.pastedNotes.trim() ? `<h2>Personal Notes</h2><div class="note-personal" data-testid="personal-note-content">${esc(lib.pastedNotes)}</div>` : ''}
        <p class="notes-tip">In the Mac app, the reader shows document titles and your pasted notes while excerpts travel only with a tutor request. Here you can preview any document. Select text and press <kbd>⌘E</kbd> to ask the tutor to explain it — except in Feynman mode, when notes stay hidden.</p>
      </div>`;
  }

  function updateNotesCharCount() {
    const el = $('#notes-char-count');
    if (el) el.textContent = `${formatNumber(referenceCharCount())} characters`;
  }

  function renderNotesContent() {
    const content = $('#notes-content');
    if (content) content.innerHTML = renderNotesContentHTML();
  }

  function updateRecallCover() {
    const pane = $('#notes-pane');
    const cover = $('#recall-cover');
    const content = $('#notes-content');
    if (!pane || !state.tutor) return;
    const hidden = state.tutor.activeMode === 'feynman';
    pane.dataset.recall = hidden ? 'true' : 'false';
    if (cover) cover.hidden = !hidden;
    if (content) {
      content.setAttribute('aria-hidden', hidden ? 'true' : 'false');
      if (hidden) content.setAttribute('inert', '');
      else content.removeAttribute('inert');
    }
  }

  function toggleNotesPreview(id) {
    state.ui.notesPreviewId = state.ui.notesPreviewId === id ? null : id;
    renderNotesContent();
  }

  function setMobilePane(pane) {
    if (pane !== 'notes' && pane !== 'tutor') return;
    state.ui.mobilePane = pane;
    const split = $('#workspace-split');
    if (split) split.dataset.mobilePane = pane;
    const notesBtn = $('[data-testid="pane-notes-btn"]');
    const tutorBtn = $('[data-testid="pane-tutor-btn"]');
    if (notesBtn) notesBtn.setAttribute('aria-pressed', pane === 'notes' ? 'true' : 'false');
    if (tutorBtn) tutorBtn.setAttribute('aria-pressed', pane === 'tutor' ? 'true' : 'false');
  }

  function toggleScratchpad() {
    if (state.view !== 'workspace' || !state.session || state.overlay) return;
    state.showScratchpad = !state.showScratchpad;
    const panel = $('#scratchpad-panel');
    const toggle = $('[data-testid="scratchpad-toggle"]');
    if (panel) panel.hidden = !state.showScratchpad;
    if (toggle) toggle.setAttribute('aria-expanded', state.showScratchpad ? 'true' : 'false');
    if (state.showScratchpad) {
      const input = $('#scratchpad-input');
      if (input) {
        input.focus({ preventScroll: true });
        input.setSelectionRange(input.value.length, input.value.length);
      }
    }
  }

  function closeScratchpad() {
    state.showScratchpad = false;
    const panel = $('#scratchpad-panel');
    const toggle = $('[data-testid="scratchpad-toggle"]');
    if (panel) panel.hidden = true;
    if (toggle) {
      toggle.setAttribute('aria-expanded', 'false');
      toggle.focus({ preventScroll: true });
    }
  }

  /* ---------- Timers, cooldown, emergency shortcut ---------- */

  function remainingSessionSeconds() {
    if (!state.session) return 0;
    const elapsedMs = Math.max(0, now() - state.session.startedAt);
    return Math.max(0, Math.ceil((state.session.plannedSeconds * 1000 - elapsedMs) / 1000));
  }

  function sessionProgress() {
    if (!state.session || state.session.plannedSeconds <= 0) return 0;
    const elapsed = Math.max(0, now() - state.session.startedAt) / 1000;
    return clamp((elapsed / state.session.plannedSeconds) * 100, 0, 100);
  }

  function cooldownRemaining(overlay) {
    const elapsedSeconds = Math.max(0, now() - overlay.startedAt) / 1000;
    return Math.max(0, Math.ceil(LIMITS.cooldownSeconds - elapsedSeconds));
  }

  function startTick() {
    stopTick();
    state.tickId = setInterval(tick, 250);
  }

  function stopTick() {
    if (state.tickId) clearInterval(state.tickId);
    state.tickId = null;
  }

  function tick() {
    if (state.view === 'workspace' && state.session) {
      const remaining = remainingSessionSeconds();
      const hudTime = $('#hud-time');
      if (hudTime) hudTime.textContent = formatClock(remaining);
      const progress = sessionProgress();
      const fill = $('#hud-progress-fill');
      if (fill) fill.style.width = `${progress}%`;
      const bar = $('#hud-progress');
      if (bar) bar.setAttribute('aria-valuenow', String(Math.round(progress)));
      document.querySelectorAll('[data-overlay-time]').forEach((node) => {
        node.textContent = formatClock(remaining);
      });
      if (remaining <= 0) {
        finishSession(true, 'completed');
        return;
      }
    }

    const overlay = state.overlay;
    if (overlay && overlay.type === 'deep' && !overlay.unlocked) {
      const remaining = cooldownRemaining(overlay);
      if (remaining <= 0) {
        overlay.unlocked = true;
        renderOverlay();
        const reflection = $('#reflection-input');
        if (reflection) reflection.focus({ preventScroll: true });
      } else {
        const timeEl = $('[data-testid="deep-cooldown-time"]');
        if (timeEl) timeEl.textContent = formatCountdown(remaining);
        const barFill = $('[data-testid="deep-cooldown-bar"]');
        if (barFill) barFill.style.width = `${((LIMITS.cooldownSeconds - remaining) / LIMITS.cooldownSeconds) * 100}%`;
        const progressbar = $('[data-testid="cooldown-progress"]');
        if (progressbar) {
          progressbar.setAttribute('aria-valuenow', String(LIMITS.cooldownSeconds - remaining));
        }
      }
    }
  }

  /* ---------- Markdown + transcript rendering ---------- */

  function inlineMarkdown(text) {
    let out = esc(text);
    out = out.replace(/`([^`]+)`/g, '<code>$1</code>');
    out = out.replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>');
    return out;
  }

  function renderMarkdown(markdown) {
    const lines = String(markdown || '').replace(/\r\n?/g, '\n').split('\n');
    const blocks = [];
    let paragraph = [];
    let listType = null;
    let listItems = [];

    const flushParagraph = () => {
      if (paragraph.length) {
        blocks.push(`<p>${inlineMarkdown(paragraph.join(' '))}</p>`);
        paragraph = [];
      }
    };
    const flushList = () => {
      if (listType && listItems.length) {
        blocks.push(`<${listType}>${listItems.map((item) => `<li>${inlineMarkdown(item)}</li>`).join('')}</${listType}>`);
      }
      listType = null;
      listItems = [];
    };

    for (const rawLine of lines) {
      const line = rawLine.replace(/\s+$/, '');
      if (!line.trim()) {
        flushParagraph();
        flushList();
        continue;
      }
      const heading = line.match(/^#{1,6}\s+(.*)$/);
      if (heading) {
        flushParagraph();
        flushList();
        blocks.push(`<h4>${inlineMarkdown(heading[1].trim())}</h4>`);
        continue;
      }
      const bullet = line.match(/^\s*[-*]\s+(.*)$/);
      if (bullet) {
        flushParagraph();
        if (listType !== 'ul') flushList();
        listType = 'ul';
        listItems.push(bullet[1].trim());
        continue;
      }
      const numbered = line.match(/^\s*\d+[.)]\s+(.*)$/);
      if (numbered) {
        flushParagraph();
        if (listType !== 'ol') flushList();
        listType = 'ol';
        listItems.push(numbered[1].trim());
        continue;
      }
      if (listType) {
        listItems[listItems.length - 1] += ` ${line.trim()}`;
        continue;
      }
      paragraph.push(line.trim());
    }
    flushParagraph();
    flushList();

    return `<div class="md">${blocks.join('')}</div>`;
  }

  function historyStats(messages) {
    const pairs = [];
    for (let i = 0; i + 1 < messages.length; i += 2) {
      const a = messages[i];
      const b = messages[i + 1];
      if (a.role === 'user' && b.role === 'assistant') pairs.push([a, b]);
    }
    let selected = 0;
    let chars = 0;
    for (let i = pairs.length - 1; i >= 0; i -= 1) {
      if (selected >= LIMITS.maxHistoryPairs) break;
      const pairChars = pairs[i].reduce((sum, message) => sum + Math.min(message.text.length, LIMITS.maxMessageChars), 0);
      if (selected > 0 && chars + pairChars > LIMITS.maxHistoryChars) break;
      selected += 1;
      chars += pairChars;
    }
    return { pairs: selected, chars };
  }

  function renderMetaHTML(meta) {
    if (!meta) return '';
    const parts = [];
    if (meta.label) parts.push(meta.label);
    if (meta.excerpts !== undefined) {
      parts.push(`Grounded in ${plural(meta.excerpts, 'excerpt')}`);
    }
    if (meta.chars !== undefined) {
      parts.push(`${formatNumber(meta.chars)} chars retrieved`);
    }
    if (meta.historyPairs > 0) {
      parts.push(`${plural(meta.historyPairs, 'history pair')} sent`);
    }
    if (!parts.length) return '';
    return `<div class="turn-meta" data-testid="turn-meta">${parts.map((part, index) => `${index ? '<span class="sep" aria-hidden="true">·</span>' : ''}<span>${esc(part)}</span>`).join('')}</div>`;
  }

  function renderTranscriptHTML(messages, mode) {
    if (!messages.length) return '';
    return `
      <div class="transcript" data-testid="transcript-${mode}">
        ${messages.map((message, index) => {
          if (message.role === 'user') {
            return `<div class="user-bubble-row"><div class="user-bubble" data-testid="user-message" data-role="user">${esc(message.text)}</div></div>`;
          }
          return `
            <div class="assistant-bubble" data-testid="assistant-message" data-role="assistant">
              <div class="assistant-head">
                ${icon('sparkles')}
                <strong>Tutor</strong>
                <button class="assistant-copy-btn" type="button" data-action="copy-message" data-mode="${esc(mode)}" data-index="${index}" aria-label="Copy tutor feedback as Markdown" title="Copy feedback as Markdown">${icon('copy')}</button>
              </div>
              ${renderMarkdown(message.text)}
              ${renderMetaHTML(message.meta)}
            </div>`;
        }).join('')}
      </div>`;
  }

  /* ---------- Tutor tabs, composer, mode panes ---------- */

  function renderTabsHTML() {
    if (!state.tutor) return '';
    const active = state.tutor.activeMode;
    const locked = Boolean(state.request);
    return MODE_ORDER.map((id) => {
      const mode = MODES[id];
      const selected = active === id;
      return `
        <button class="tutor-tab" type="button" role="tab" id="tab-${id}" data-action="switch-mode" data-mode="${id}" data-testid="mode-tab-${id}" aria-selected="${selected ? 'true' : 'false'}" aria-controls="tutor-body" title="${esc(mode.label)} (⌘${mode.key})" ${locked ? 'disabled' : ''}>
          ${icon(mode.icon)}
          <span class="tab-label">${esc(mode.label)}</span>
        </button>`;
    }).join('');
  }

  function composerPlaceholder(mode, messages) {
    const hasMessages = messages.length > 0;
    if (mode === 'grade') return hasMessages ? 'Ask about this feedback…' : 'Anything specific to check?';
    if (mode === 'explain') return hasMessages ? 'Ask a follow-up…' : 'Ask about your notes…';
    if (mode === 'feynman') return hasMessages ? 'Revise your explanation or ask a follow-up…' : 'Explain the topic in your own words…';
    return '';
  }

  function renderComposerHTML() {
    if (!state.tutor) return '';
    const active = state.tutor.activeMode;
    if (active === 'quiz') return '';
    const ms = state.tutor.modes[active];
    const disabled = Boolean(state.request);
    const tall = active === 'feynman';
    const error = state.ui.tutorError
      ? `<p class="composer-error" id="composer-error" data-testid="composer-error" role="alert">${icon('alert')}<span>${esc(state.ui.tutorError)}</span></p>`
      : '';
    return `
      <div class="composer-inner">
        <form class="composer ${tall ? 'is-tall' : ''}" data-form="composer" data-testid="tutor-composer-form" novalidate>
          <label class="sr-only" for="tutor-input">Message to the tutor</label>
          <textarea id="tutor-input" data-input="tutor-draft" data-testid="tutor-input" rows="2" placeholder="${esc(composerPlaceholder(active, ms.messages))}" ${disabled ? 'disabled' : ''} spellcheck="true">${esc(ms.draft)}</textarea>
          <div class="composer-foot">
            <span class="composer-hint"><kbd>⌘↩</kbd> to send <span aria-hidden="true">·</span> local scripted tutor</span>
            <button class="send-btn" type="submit" data-testid="tutor-send-btn" aria-label="Send message" title="Send message" ${disabled ? 'disabled' : ''}>${icon('send')}</button>
          </div>
        </form>
        ${error}
      </div>`;
  }

  function renderRequestHTML(request) {
    const mode = request.mode;
    const thinkingLabel = mode === 'quiz'
      ? 'Building a question…'
      : mode === 'grade'
        ? 'Reading your working…'
        : 'Studying your notes…';
    let html = `
      <div class="thinking-row" data-testid="thinking-row">
        <span class="spinner" aria-hidden="true"></span>
        <span class="thinking-text">${esc(thinkingLabel)}</span>
        <button class="stop-btn" type="button" data-action="stop-request" data-testid="stop-request-btn" aria-label="Stop response">${icon('stop')}<span>Stop</span></button>
      </div>`;
    if (request.kind === 'tutor' && request.phase === 'streaming') {
      html += `
        <div class="streaming-box" data-testid="streaming-box">
          <div class="streaming-label">Receiving response…</div>
          <div class="streaming-text" id="streaming-text" data-testid="streaming-text">${esc(request.streamText || '')}</div>
        </div>`;
    }
    return html;
  }

  function sampleCalloutHTML() {
    return `
      <div class="sample-callout" data-testid="sample-worksheet-callout">
        <strong>${icon('checks')}Try the scripted grading flow</strong>
        <p>Load a sample Algebra II worksheet and get line-by-line feedback against the notes. The local demo grader can't read arbitrary handwriting, so a photo you add here is preview-only.</p>
        <div class="photo-actions">
          <button class="btn btn-primary btn-compact" type="button" data-action="use-sample-worksheet" data-testid="sample-worksheet-btn">${icon('checks')}<span>Use sample worksheet</span></button>
          <button class="btn btn-secondary btn-compact" type="button" data-action="pick-work-image" data-testid="choose-photo-btn">${icon('image')}<span>Choose a photo</span></button>
        </div>
      </div>`;
  }

  function worksheetPaperHTML() {
    return `
      <div class="worksheet-paper" role="img" data-testid="sample-worksheet-image" aria-label="Sample handwritten Algebra II worksheet with four steps. Step three says the parabola opens upward.">
        <div class="ws-head"><span>Algebra II · Practice 6.2</span><span>Name: Demo Student</span></div>
        <div class="ws-prompt">Find the vertex and the maximum value of y = −2(x − 3)² + 8.</div>
        <div class="ws-line">1. y = −2(x − 3)² + 8 &nbsp; (already vertex form)</div>
        <div class="ws-line">2. vertex = (3, 8) ✓</div>
        <div class="ws-line is-wrong">3. a = −2, so the parabola opens upward ✗</div>
        <div class="ws-line">4. maximum is 8 at x = 3</div>
      </div>`;
  }

  function renderGradeHTML(ms) {
    const hasMessages = ms.messages.length > 0;
    const image = ms.image;
    let tools = '';
    if (image) {
      const preview = image.kind === 'sample'
        ? worksheetPaperHTML()
        : `<img src="${esc(image.url)}" alt="Preview of uploaded worksheet ${esc(image.name)}">`;
      const caption = image.kind === 'sample'
        ? 'sample-worksheet.svg · bundled demo image'
        : `${image.name} · preview only in this browser demo`;
      tools = `
        <div class="work-preview" data-testid="work-image-preview">${preview}</div>
        <div class="work-preview-caption"><span>${esc(caption)}</span><span>${image.kind === 'sample' ? 'scripted grader ready' : 'not readable by the scripted grader'}</span></div>
        <div class="photo-actions">
          ${image.kind === 'file' ? `<button class="btn btn-primary btn-compact" type="button" data-action="use-sample-worksheet" data-testid="sample-worksheet-btn">${icon('checks')}<span>Use sample worksheet</span></button>` : ''}
          <button class="btn btn-secondary btn-compact" type="button" data-action="pick-work-image" data-testid="choose-photo-btn">${icon('image')}<span>${image.kind === 'file' ? 'Replace photo' : 'Choose a photo'}</span></button>
          <button class="btn btn-ghost btn-compact" type="button" data-action="remove-work-image" data-testid="remove-image-btn">${icon('x')}<span>Remove</span></button>
        </div>`;
    } else {
      tools = sampleCalloutHTML();
    }
    return `
      <h3 class="tutor-title">Check my work</h3>
      <p class="tutor-desc">${hasMessages ? 'Ask a follow-up about the feedback below, or replace the photo to grade again.' : 'Upload a photo of your working. I\'ll compare it against your study library.'}</p>
      <div class="grade-tools">
        ${tools}
        <input type="file" id="work-image-input" data-change="work-image" data-testid="work-image-input" accept="image/*" hidden>
      </div>`;
  }

  function renderExplainHTML(ms, request) {
    const busy = Boolean(request);
    const suggestions = !ms.messages.length && !busy
      ? `
        <p class="suggestion-label">Try one of these</p>
        <div class="suggestions">
          ${EXPLAIN_SUGGESTIONS.map((text) => `
            <button class="suggestion-btn" type="button" data-action="suggestion" data-mode="explain" data-text="${esc(text)}" data-testid="explain-suggestion">
              <span>${esc(text)}</span>${icon('arrow-right')}
            </button>`).join('')}
        </div>`
      : '';
    return `
      <h3 class="tutor-title">Make it click.</h3>
      <p class="tutor-desc">Ask a question about your notes — or select a passage in the reference pane and press <kbd>⌘E</kbd>. Follow-ups keep this mode's conversation thread.</p>
      ${suggestions}`;
  }

  function renderFeynmanHTML(ms, request) {
    const busy = Boolean(request);
    const guide = !ms.messages.length && !busy
      ? `
        <div class="guide-list" aria-label="Feynman steps">
          <div class="guide-item"><span class="guide-num">1</span><span>Use your own words</span></div>
          <div class="guide-item"><span class="guide-num">2</span><span>Explain why it works</span></div>
          <div class="guide-item"><span class="guide-num">3</span><span>Include a concrete example</span></div>
        </div>`
      : '';
    return `
      <span class="tutor-hero-icon">${icon('brain')}</span>
      <h3 class="tutor-title">Explain it from memory.</h3>
      <p class="tutor-desc">Imagine you\'re teaching this topic to someone who has never encountered it before. Your notes are hidden while you write; feedback checks your explanation against them.</p>
      ${guide}`;
  }

  function renderQuizEmptyHTML() {
    const hasBank = state.session && state.session.quizDeck.length > 0;
    if (!hasBank) {
      return `
        <div class="quiz-empty" data-testid="quiz-empty">
          <span class="tutor-hero-icon">${icon('stack')}</span>
          <h3>Quiz bank needs a sample document</h3>
          <p>The demo\'s multiple-choice questions are tied to the bundled sample documents. Restore a sample document on Setup to use Quiz Me; your own files still work with library search and Check Work.</p>
        </div>`;
    }
    return `
      <div class="quiz-empty" data-testid="quiz-empty">
        <span class="tutor-hero-icon">${icon('stack')}</span>
        <h3>Test your understanding</h3>
        <p>Generate active-recall questions from your study materials — one multiple-choice question at a time. No chat history is sent.</p>
        <button class="btn btn-primary" type="button" data-action="quiz-start" data-testid="quiz-start-btn">${icon('sparkles')}<span>Generate question</span></button>
      </div>`;
  }

  function renderQuizCardHTML(ms) {
    const q = ms.question;
    const answered = ms.selected !== null;
    const letters = ['A', 'B', 'C', 'D'];
    const stats = state.session ? state.session.stats : { quizCorrect: 0, quizTotal: 0 };
    const optionsHTML = q.options.map((option, index) => {
      let cls = 'quiz-option';
      let resultIcon = '';
      if (answered) {
        if (index === q.correctIndex) {
          cls += ' is-correct';
          resultIcon = icon('check-circle', 'result-icon');
        } else if (index === ms.selected) {
          cls += ' is-wrong';
          resultIcon = icon('x-circle', 'result-icon');
        } else {
          cls += ' is-muted';
        }
      }
      return `
        <button class="${cls}" type="button" data-action="quiz-option" data-index="${index}" data-testid="quiz-option" ${answered ? 'disabled' : ''}>
          <span class="quiz-letter">${letters[index]}</span>
          <span class="quiz-option-text">${esc(option)}</span>
          ${resultIcon}
        </button>`;
    }).join('');

    let feedback = '';
    if (answered) {
      const correct = ms.selected === q.correctIndex;
      feedback = `
        <div class="quiz-feedback" data-testid="quiz-feedback">
          <div class="quiz-feedback-head ${correct ? 'is-correct' : 'is-wrong'}">${icon(correct ? 'check-circle' : 'x-circle')}<span>${correct ? 'Correct!' : 'Not quite.'}</span></div>
          <p>${esc(q.explanation)}</p>
          <div class="confidence-wrap">
            <span class="confidence-label">How confident were you?</span>
            <div class="confidence-options">
              ${[['1', 'Unsure'], ['2', 'Okay'], ['3', 'Confident']].map(([value, label]) => `
                <button class="confidence-btn" type="button" data-action="quiz-confidence" data-value="${value}" data-testid="quiz-confidence-${value}" aria-pressed="${ms.confidence === Number(value) ? 'true' : 'false'}">${label}</button>`).join('')}
            </div>
          </div>
        </div>
        <div class="quiz-next-row">
          <button class="btn btn-primary" type="button" data-action="quiz-next" data-testid="quiz-next-btn">${icon('arrow-right')}<span>Next question</span></button>
        </div>`;
    }

    return `
      <div class="quiz-card" data-testid="quiz-card">
        <div class="quiz-top">
          <span class="quiz-concept">${esc(q.concept)}</span>
          <span class="quiz-stats" data-testid="quiz-stats">${stats.quizCorrect} / ${stats.quizTotal} correct</span>
        </div>
        <h3 class="quiz-question" data-testid="quiz-question">${esc(q.question)}</h3>
        <div class="quiz-options">${optionsHTML}</div>
        ${feedback}
      </div>`;
  }

  function renderQuizHTML(ms, request) {
    if (request) return '';
    if (ms.question) return renderQuizCardHTML(ms);
    return renderQuizEmptyHTML();
  }

  function renderTutorBodyHTML() {
    if (!state.tutor) return '';
    const active = state.tutor.activeMode;
    const ms = state.tutor.modes[active];
    const req = state.request && state.request.mode === active ? state.request : null;
    let html = '';
    if (active === 'grade') html = renderGradeHTML(ms);
    else if (active === 'explain') html = renderExplainHTML(ms, req);
    else if (active === 'feynman') html = renderFeynmanHTML(ms, req);
    else if (active === 'quiz') html = renderQuizHTML(ms, req);
    if (active !== 'quiz') html += renderTranscriptHTML(ms.messages, active);
    if (req) html += renderRequestHTML(req);
    return html;
  }

  function renderTutor({ scroll = 'none' } = {}) {
    if (!state.tutor || state.view !== 'workspace') return;
    const tabsEl = $('#tutor-tabs');
    const bodyEl = $('#tutor-body');
    const composerEl = $('#tutor-composer');
    const statusEl = $('#tutor-status');
    if (!tabsEl || !bodyEl) return;
    tabsEl.innerHTML = renderTabsHTML();
    bodyEl.innerHTML = renderTutorBodyHTML();
    if (composerEl) composerEl.innerHTML = renderComposerHTML();
    const request = state.request;
    if (statusEl) {
      statusEl.hidden = !request;
      statusEl.innerHTML = request ? `${icon('sparkles')}<span>Thinking</span>` : '';
    }
    updateRecallCover();
    if (scroll === 'top') {
      const scroller = $('#tutor-scroll');
      if (scroller) scroller.scrollTop = 0;
    } else if (scroll === 'bottom') {
      requestAnimationFrame(() => {
        const scroller = $('#tutor-scroll');
        if (scroller) scroller.scrollTop = scroller.scrollHeight;
      });
    }
  }

  function renderComposerOnly() {
    const composerEl = $('#tutor-composer');
    if (composerEl) composerEl.innerHTML = renderComposerHTML();
  }

  function showTutorError(message) {
    state.ui.tutorError = message;
    renderComposerOnly();
  }

  function clearTutorError() {
    if (!state.ui.tutorError) return;
    state.ui.tutorError = '';
    const error = $('#composer-error');
    if (error) error.remove();
  }

  function updateHUDUsage() {
    if (!state.session) return;
    const el = $('#hud-usage');
    if (el) el.textContent = usageLabelNow();
  }

  /* ---------- Tutor mode switching + request lifecycle ---------- */

  function switchMode(mode, { silent = false } = {}) {
    if (!state.tutor || !MODE_ORDER.includes(mode)) return false;
    if (state.request) {
      if (!silent) toast('Finish or stop the current response before switching modes.');
      return false;
    }
    state.tutor.activeMode = mode;
    state.ui.tutorError = '';
    setMobilePane('tutor');
    renderTutor({ scroll: 'top' });
    return true;
  }

  function setTutorDraft(value) {
    if (!state.tutor) return;
    state.tutor.modes[state.tutor.activeMode].draft = value;
  }

  function submitTutorPrompt() {
    if (!state.session || !state.tutor || state.view !== 'workspace' || state.overlay) return;
    if (state.request) return;
    const mode = state.tutor.activeMode;
    if (mode === 'quiz') {
      startQuizQuestion();
      return;
    }
    const ms = state.tutor.modes[mode];
    const draftRaw = ms.draft || '';
    const cleaned = draftRaw.trim();
    const priorMessages = ms.messages.slice();

    if (mode === 'grade') {
      if (!ms.image) {
        showTutorError('Add a photo of your work first.');
        const btn = $('[data-testid="sample-worksheet-btn"]');
        if (btn) btn.focus({ preventScroll: true });
        return;
      }
      if (priorMessages.length > 0 && !cleaned) {
        showTutorError('Ask a follow-up about the feedback first.');
        const input = $('#tutor-input');
        if (input) input.focus({ preventScroll: true });
        return;
      }
    } else if (mode === 'explain') {
      if (!cleaned) {
        showTutorError('Write a question about your notes first.');
        const input = $('#tutor-input');
        if (input) input.focus({ preventScroll: true });
        return;
      }
    } else if (mode === 'feynman') {
      if (!cleaned) {
        showTutorError('Write your explanation from memory first.');
        const input = $('#tutor-input');
        if (input) input.focus({ preventScroll: true });
        return;
      }
    }

    state.ui.tutorError = '';
    const recentHistoryText = priorMessages.slice(-6).map((m) => m.text).join('\n');
    let primaryQuery = cleaned;
    if (mode === 'grade' && ms.image.kind === 'sample') {
      const sampleSeed = 'quadratic functions vertex form maximum value leading coefficient parabola opens downward';
      primaryQuery = cleaned ? `${cleaned}\n${sampleSeed}` : sampleSeed;
    }
    const retrievalQuery = [primaryQuery, recentHistoryText].filter((part) => part && part.trim()).join('\n');
    const retrieval = retrieve(retrievalQuery, { limit: LIMITS.maxExcerpts, maxChars: LIMITS.maxReferenceChars });
    const answer = buildTutorAnswer({ mode, query: cleaned, priorMessages, retrieval, image: ms.image });
    const hist = historyStats(priorMessages);
    const label = answer.gradeLabel !== undefined ? answer.gradeLabel : null;
    const meta = {
      excerpts: retrieval.hits.length,
      chars: retrieval.usedChars,
      historyPairs: hist.pairs,
      label
    };

    const userText = mode === 'grade'
      ? (cleaned || 'Please grade my handwritten work.')
      : cleaned;
    const userMessage = { role: 'user', text: userText };
    ms.messages.push(userMessage);
    ms.draft = '';
    ms.thinking = true;
    ms.streamText = '';

    const request = {
      kind: 'tutor',
      mode,
      phase: 'thinking',
      draft: draftRaw,
      answer: answer.text,
      meta,
      userMessageRef: userMessage,
      pushedUser: true,
      timeoutId: null,
      intervalId: null,
      streamCount: 0,
      streamText: '',
      stepSize: Math.max(4, Math.ceil(answer.text.length / 85))
    };
    state.request = request;

    const inputChars = userText.length + retrieval.usedChars + 600 + hist.chars;
    state.session.usage.input += Math.max(1, Math.floor(inputChars / 4)) + (mode === 'grade' && ms.image ? 1000 : 0);
    updateHUDUsage();
    renderTutor({ scroll: 'bottom' });

    request.timeoutId = setTimeout(() => {
      if (state.request !== request) return;
      request.timeoutId = null;
      request.phase = 'streaming';
      request.startedAt = now();
      renderTutor({ scroll: 'bottom' });
      request.intervalId = setInterval(() => streamTutorStep(request), 15);
    }, 360);
  }

  function streamTutorStep(request) {
    if (state.request !== request) return;
    request.streamCount = Math.min(request.answer.length, request.streamCount + request.stepSize);
    request.streamText = request.answer.slice(0, request.streamCount);
    const el = $('#streaming-text');
    if (el) el.textContent = request.streamText;
    const scroller = $('#tutor-scroll');
    if (scroller) scroller.scrollTop = scroller.scrollHeight;
    if (request.streamCount >= request.answer.length) finalizeTutorRequest(request);
  }

  function clearRequestTimers(request) {
    if (!request) return;
    if (request.timeoutId) clearTimeout(request.timeoutId);
    if (request.intervalId) clearInterval(request.intervalId);
    request.timeoutId = null;
    request.intervalId = null;
  }

  function finalizeTutorRequest(request) {
    clearRequestTimers(request);
    if (state.request !== request) return;
    const ms = state.tutor.modes[request.mode];
    ms.thinking = false;
    ms.streamText = '';
    ms.messages.push({ role: 'assistant', text: request.answer, meta: request.meta });
    state.request = null;
    if (state.session) {
      state.session.stats.tutorTurns += 1;
      if (request.mode === 'grade') state.session.stats.workChecks += 1;
      state.session.usage.output += Math.max(1, Math.floor(request.answer.length / 4));
    }
    updateHUDUsage();
    renderTutor({ scroll: 'bottom' });
  }

  function cancelActiveRequest({ restoreDraft = true, silent = false, render = true } = {}) {
    const request = state.request;
    if (!request) return;
    clearRequestTimers(request);
    state.request = null;
    if (state.tutor) {
      const ms = state.tutor.modes[request.mode];
      if (ms) {
        ms.thinking = false;
        ms.streamText = '';
        if (request.pushedUser && ms.messages.length && ms.messages[ms.messages.length - 1] === request.userMessageRef) {
          ms.messages.pop();
        }
        if (restoreDraft && request.kind !== 'quiz') ms.draft = request.draft;
      }
    }
    if (render && state.view === 'workspace' && state.session) {
      renderTutor({ scroll: 'none' });
      if (restoreDraft && request.kind !== 'quiz') {
        const input = $('#tutor-input');
        if (input) input.focus({ preventScroll: true });
      }
    }
    if (!silent) {
      toast(request.kind === 'quiz' ? 'Question canceled.' : 'Response stopped. Your prompt is back in the box.');
    }
  }

  /* ---------- Check Work image handling ---------- */

  function releaseImageURL(image) {
    if (image && image.url) {
      try { URL.revokeObjectURL(image.url); } catch { /* ignore */ }
    }
  }

  function setGradeImage(image) {
    if (!state.tutor) return;
    const ms = state.tutor.modes.grade;
    if (state.request) return;
    releaseImageURL(ms.image);
    ms.image = image;
    clearTutorError();
    renderTutor({ scroll: 'none' });
  }

  function handleWorkImageFiles(fileList) {
    const files = Array.from(fileList || []);
    if (!files.length || !state.tutor) return;
    const file = files[0];
    if (!file.type || !file.type.startsWith('image/')) {
      showTutorError('Choose an image file for the photo preview.');
      return;
    }
    if (file.size > 8_000_000) {
      showTutorError('That image is over the 8 MB demo preview cap.');
      return;
    }
    let url = '';
    try {
      url = URL.createObjectURL(file);
    } catch {
      showTutorError('That image could not be previewed in this browser.');
      return;
    }
    setGradeImage({ kind: 'file', name: file.name, url });
    toast('Photo loaded as a local preview. The scripted grader only reads the sample worksheet.');
  }

  function useSampleWorksheet() {
    if (!state.tutor || state.request) return;
    setGradeImage({ kind: 'sample', name: 'sample-worksheet.svg', url: null });
    toast('Sample worksheet loaded — press Send to check it.');
    const send = $('[data-testid="tutor-send-btn"]');
    if (send) send.focus({ preventScroll: true });
  }

  /* ---------- Quiz ---------- */

  function pickNextQuizQuestion() {
    if (!state.session) return null;
    const session = state.session;
    if (!session.quizDeck.length) return null;
    if (session.quizPos >= session.quizDeck.length) {
      session.quizDeck = shuffle(session.quizDeck);
      if (session.quizDeck.length > 1 && session.quizDeck[0] === session.lastQuizId) {
        session.quizDeck.push(session.quizDeck.shift());
      }
      session.quizPos = 0;
    }
    const id = session.quizDeck[session.quizPos++];
    session.lastQuizId = id;
    return QUIZ_BANK.find((q) => q.id === id) || null;
  }

  function startQuizQuestion() {
    if (!state.session || !state.tutor || state.request || state.overlay) return;
    state.ui.tutorError = '';
    const ms = state.tutor.modes.quiz;
    if (!state.session.quizDeck.length) {
      toast('Quiz Me needs a bundled sample document in the library.');
      return;
    }
    const question = pickNextQuizQuestion();
    if (!question) return;
    ms.question = null;
    ms.selected = null;
    ms.confidence = 0;
    ms.currentRecord = null;
    ms.thinking = true;
    const request = {
      kind: 'quiz',
      mode: 'quiz',
      phase: 'thinking',
      question,
      timeoutId: null,
      intervalId: null
    };
    state.request = request;
    state.session.usage.input += 25;
    updateHUDUsage();
    renderTutor({ scroll: 'bottom' });
    request.timeoutId = setTimeout(() => {
      if (state.request !== request) return;
      request.timeoutId = null;
      if (!state.session || state.view !== 'workspace' || !state.tutor) {
        state.request = null;
        return;
      }
      const qms = state.tutor.modes.quiz;
      qms.question = question;
      qms.selected = null;
      qms.confidence = 0;
      qms.currentRecord = null;
      qms.thinking = false;
      state.request = null;
      renderTutor({ scroll: 'top' });
    }, 420);
  }

  function answerQuiz(index) {
    if (!state.session || !state.tutor || state.request) return;
    const ms = state.tutor.modes.quiz;
    if (!ms.question || ms.selected !== null) return;
    if (!Number.isInteger(index) || index < 0 || index > 3) return;
    const q = ms.question;
    const correct = index === q.correctIndex;
    ms.selected = index;
    state.session.stats.quizTotal += 1;
    if (correct) state.session.stats.quizCorrect += 1;
    const record = {
      questionId: q.id,
      concept: q.concept,
      question: q.question,
      options: q.options.slice(),
      correctIndex: q.correctIndex,
      selectedIndex: index,
      explanation: q.explanation,
      correct,
      confidence: 0
    };
    ms.currentRecord = record;
    state.session.quizRecords.push(record);
    renderTutor({ scroll: 'none' });
    requestAnimationFrame(() => {
      const feedback = $('.quiz-feedback');
      if (feedback) feedback.scrollIntoView({ block: 'nearest' });
    });
  }

  function setQuizConfidence(value) {
    if (!state.session || !state.tutor || state.request) return;
    if (![1, 2, 3].includes(value)) return;
    const ms = state.tutor.modes.quiz;
    if (ms.selected === null || !ms.currentRecord) return;
    ms.confidence = value;
    ms.currentRecord.confidence = value;
    renderTutor({ scroll: 'none' });
  }

  /* ---------- Local scripted tutor: topic detection ---------- */

  function docExists(docId) {
    return state.library.docs.some((doc) => doc.id === docId);
  }

  function detectTopic(text) {
    const value = String(text || '');
    let best = null;
    for (const [topic, config] of Object.entries(TOPICS)) {
      let score = 0;
      for (const re of config.strong) if (re.test(value)) score += 3;
      for (const re of config.weak) if (re.test(value)) score += 1;
      if (score > 0 && (!best || score > best.score)) best = { topic, score };
    }
    return best;
  }

  function detectTopicContext(current, context) {
    const cur = detectTopic(current);
    if (cur && cur.score >= 2) return { ...cur, source: 'current' };
    const ctx = detectTopic(context);
    if (ctx && ctx.score >= 1) return { ...ctx, source: 'history' };
    if (cur && cur.score >= 1) return { ...cur, source: 'current' };
    return null;
  }

  /* ---------- Check Work ---------- */

  function sampleGradeAnswer() {
    return '## Overall assessment\nYour setup is right, but one conclusion flips. You correctly read the vertex as **(3, 8)** and identified **a = −2**, yet you wrote that the parabola opens upward. Because **a < 0**, the parabola opens **downward**, so the vertex is a **maximum**, not a minimum. [Page 1]\n\n## Correct steps\n- Rewrote the quadratic in vertex form: **y = −2(x − 3)² + 8**; h = 3 and k = 8. [Page 1]\n- Identified the vertex as **(3, 8)** and substituted x = 3 to check that y = 8. [Page 1]\n- Stated the maximum value is **8** at **x = 3** — that conclusion is correct. [Page 3]\n\n## Fix these steps\n- Step 3 should say: **“a = −2 < 0, so the parabola opens downward.”** A negative leading coefficient always opens downward. [Page 3]\n- Make the range explicit: because the vertex is a maximum, the range is **y ≤ 8** (all real numbers for the domain). [Page 1]\n\n## Your next hint\nLook at the squared term. Since **(x − 3)² ≥ 0**, multiplying by −2 makes −2(x − 3)² ≤ 0. Adding 8 can therefore never produce more than 8, and it reaches 8 exactly when x = 3. [Page 3]';
  }

  function gradeFollowUpSign() {
    return 'Your step 3 flips the sign of **a**. In **y = −2(x − 3)² + 8**, a = −2, and a negative leading coefficient means the parabola opens **downward**, so the vertex is a **maximum** — not a minimum. [Page 1]\n\n' + vertexWhyAnswer();
  }

  function customWorksheetNotice(retrieval) {
    let text = '## Demo limitation\nThe browser demo can\'t read arbitrary handwriting. Your uploaded photo stays in this tab as a preview, and the scripted grader only knows the bundled Algebra II worksheet. [Page 3]\n\n## Try the full Check Work flow\nChoose **Use sample worksheet**, then press Send with the box empty or with a note. You\'ll get a line-by-line assessment, a follow-up you can ask about, and the check counted in your session summary.';
    if (retrieval.hits.length) {
      text += `\n\nIf your question was about the notes rather than the photo, the closest retrieved passage is from **${retrieval.hits[0].title}** (${retrieval.hits[0].location}).`;
    }
    return text;
  }

  /* ---------- Explain: quadratic functions ---------- */

  function vertexFormBaseAnswer() {
    return 'Vertex form is **f(x) = a(x − h)² + k**. It gives you the vertex directly as **(h, k)**, and the sign of **a** tells you whether that vertex is a maximum or a minimum. [Page 1]\n\n- If **a > 0**, the parabola opens **upward**. The squared term is never negative, so k is the **minimum** value.\n- If **a < 0**, the parabola opens **downward**. Multiplying the squared term by a negative makes it non-positive, so k is the **maximum** value.\n\nFor **y = −2(x − 3)² + 8**, a = −2, h = 3, and k = 8. Because a < 0, the parabola opens downward; the maximum is **8**, at **x = 3**, and the range is **y ≤ 8**. [Page 1]\n\nThe axis of symmetry is **x = h = 3**, so the parabola mirrors itself on both sides of that line.';
  }

  function confirmExampleAnswer() {
    return 'That\'s right. For **y = −2(x − 3)² + 8**, the vertex is **(3, 8)**. Because **a = −2 < 0**, the parabola opens downward, so the vertex is a **maximum**: the largest output is **8**, and it occurs at **x = 3**. The domain is all real numbers, the range is **y ≤ 8**, and the axis of symmetry is **x = 3**. [Page 1]\n\nA quick check: (x − 3)² ≥ 0, so −2(x − 3)² ≤ 0, and adding 8 gives **y ≤ 8**. Equality happens only when x − 3 = 0, which is x = 3. [Page 3]';
  }

  function discriminantAnswer() {
    return 'The **discriminant** of **ax² + bx + c = 0** is **b² − 4ac**. It tells you how many real x-intercepts the parabola has: [Page 2]\n\n- **Positive (b² − 4ac > 0):** two distinct real solutions — the parabola crosses the x-axis twice.\n- **Zero (b² − 4ac = 0):** one repeated real solution — the vertex touches the x-axis.\n- **Negative (b² − 4ac < 0):** no real solutions — the parabola never crosses the x-axis.\n\nThe full formula is **x = (−b ± √(b² − 4ac)) / (2a)**. For example, x² − 6x + 9 = 0 has discriminant 36 − 36 = 0, so it has one repeated real solution, x = 3. [Page 2]';
  }

  function completingSquareAnswer() {
    return '**Completing the square** rewrites standard form as vertex form, so the vertex becomes visible. Start with **y = ax² + bx + c**:\n\n1. Factor **a** from the x-terms: y = a(x² + (b/a)x) + c.\n2. Take half of the new x-coefficient, square it, and add and subtract it inside the parentheses: the value is **(b / 2a)²**.\n3. Rewrite the perfect square as **(x + b/(2a))²**, then distribute **a** and combine the constants outside.\n\nThe result has h = −b/(2a) and k = c − b²/(4a), which is exactly the vertex formula. [Page 1] [Page 2]';
  }

  function rootsAnswer() {
    return 'The **roots** (or x-intercepts) are where **f(x) = 0**; they are separate from the vertex unless the vertex lies on the x-axis. [Page 2]\n\n- **Quadratic formula:** x = (−b ± √(b² − 4ac)) / (2a).\n- **Discriminant b² − 4ac:** positive gives two real roots, zero gives one repeated root, negative gives no real roots.\n- **Factoring:** write ax² + bx + c = a(x − r₁)(x − r₂) when the roots are nice; the factored form immediately displays r₁ and r₂.\n\nFor graphing, the vertex is still (h, k) from vertex form, and the roots tell you where the parabola crosses the x-axis. [Page 2]';
  }

  function vertexWhyAnswer() {
    return 'In **f(x) = a(x − h)² + k**, the squared term **(x − h)²** is always greater than or equal to 0. Its smallest value is 0, and that happens only at **x = h**.\n\n- If **a < 0**, multiplying a non-negative quantity by a negative makes **a(x − h)² ≤ 0**. So f(x) can never exceed **k**; the largest output is k, at x = h. That makes **(h, k)** a **maximum**.\n- If **a > 0**, then **a(x − h)² ≥ 0**, so f(x) is never less than k; the vertex is a **minimum**.\n\nFor **y = −2(x − 3)² + 8**, −2(x − 3)² is always ≤ 0, so y ≤ 8. The maximum is **8** at **x = 3**, and the range is **y ≤ 8**. [Page 1] [Page 3]';
  }

  function signOfAAnswer() {
    return 'The sign of **a** is the first thing to check. [Page 1]\n\n- **a > 0:** the parabola opens **upward**; the vertex is a **minimum**, and k is the smallest value.\n- **a < 0:** the parabola opens **downward**; the vertex is a **maximum**, and k is the largest value.\n\nFor **y = −2(x − 3)² + 8**, a = −2, so it opens downward and has a maximum of **8** at x = 3. Writing “opens upward” here is a common mistake even when the vertex is right. [Page 3]';
  }

  function domainRangeAnswer() {
    return 'Every quadratic has **domain: all real numbers**, because you can square any real x. The **range** depends on the vertex and the sign of a: [Page 1]\n\n- If **a > 0** (opens upward), the minimum is k, so the range is **y ≥ k**.\n- If **a < 0** (opens downward), the maximum is k, so the range is **y ≤ k**.\n\nFor **y = −2(x − 3)² + 8**, the vertex is (3, 8), a < 0, and the range is **y ≤ 8**. The axis of symmetry is the vertical line **x = 3**.';
  }

  function quadraticBridgeAnswer() {
    return 'Adding to the last answer: keep coming back to **f(x) = a(x − h)² + k**. The vertex is **(h, k)**, the axis of symmetry is **x = h**, and the sign of **a** decides whether k is a maximum or a minimum. [Page 1]\n\nIf you want to check a specific equation, put it in vertex form or compare it to **y = −2(x − 3)² + 8**: here a = −2, h = 3, k = 8, so the parabola opens downward and has a maximum of **8** at **x = 3**.';
  }

  /* ---------- Explain: cell division ---------- */

  function cellOverviewAnswer() {
    return 'The cell cycle alternates between **interphase** — growth, DNA replication, and checkpoints — and **cell division**. Mitosis divides the nucleus in four stages: [Page 1]\n\n1. **Prophase:** chromatin condenses into visible chromosomes, each made of two sister chromatids held at a centromere; the spindle begins to form.\n2. **Metaphase:** chromosomes line up along the metaphase plate.\n3. **Anaphase:** sister chromatids separate and move to opposite poles.\n4. **Telophase:** nuclear envelopes reform and chromosomes begin to decondense.\n\n**Cytokinesis** then splits the cytoplasm into two daughter cells. Before all this, DNA replication happens in **S phase**. [Page 1] [Page 2]';
  }

  function cellStagesAnswer() {
    return 'Mitosis has four stages, followed by cytokinesis: [Page 1]\n\n1. **Prophase** — chromatin condenses into visible chromosomes, each with two sister chromatids joined at a centromere; the spindle starts to form and the nuclear envelope breaks down.\n2. **Metaphase** — chromosomes line up along the metaphase plate. The spindle assembly checkpoint waits until every chromosome is properly attached.\n3. **Anaphase** — sister chromatids separate and are pulled to opposite poles.\n4. **Telophase** — nuclear envelopes reform around the two sets of chromosomes, and the chromosomes begin to decondense.\n\n**Cytokinesis** then divides the cytoplasm. The whole sequence follows interphase, where DNA was copied during S phase. [Page 1] [Page 2]';
  }

  function cellCondenseAnswer() {
    return 'Chromosomes condense so the long, tangled DNA from interphase can be packaged into compact units that move without tangling or breaking. [Page 2]\n\nDuring prophase, chromatin condenses into visible chromosomes, each made of two **sister chromatids** held together at a **centromere**. Condensing keeps the strands from tangling and lets the spindle attach and pull them apart accurately during **anaphase**. [Page 1]\n\nIf chromosomes fail to condense or separate correctly, daughter cells can end up with chromosome breaks, missing or extra chromosomes (aneuploidy), or may die.';
  }

  function cellCheckpointAnswer() {
    return 'Checkpoints pause the cell cycle until conditions are safe: [Page 2]\n\n- **G1 checkpoint:** is the cell large enough, does it have enough nutrients, and has it received growth signals?\n- **G2 checkpoint:** is DNA replication complete and undamaged?\n- **Spindle assembly checkpoint (metaphase):** is every chromosome properly attached to the spindle before anaphase begins?\n\nThese transitions are controlled by **cyclins** and **cyclin-dependent kinases (CDKs)**. If DNA is damaged, checkpoint proteins can halt the cycle for repair or trigger apoptosis. When checkpoints fail, mutations accumulate and cells may divide without control — a hallmark of cancer. [Page 2] [Page 3]';
  }

  function cellReplicationAnswer() {
    return 'DNA replication happens during **S phase of interphase**, before mitosis begins. It produces two copies of every chromosome, so each chromosome entering mitosis consists of two **sister chromatids** held together at a centromere. [Page 2]\n\nAfter replication, the cell passes the **G2 checkpoint**, which checks that replication is complete and the DNA is undamaged. Then mitosis can separate the copies accurately. [Page 2]';
  }

  function cellBinaryAnswer() {
    return '**Binary fission** is the simpler cell division used by bacteria. The circular chromosome is copied, the cell elongates, and the membrane pinches inward to form two cells. [Page 3]\n\nMitosis and binary fission both produce copies, but only mitosis uses a **spindle** and a **nucleus**. Bacterial cells do not undergo mitosis.';
  }

  function cellFollowUpAnswer() {
    return 'The key idea to hold onto is **accurate separation**. Condensing prevents tangling, the spindle pulls sister chromatids apart in anaphase, and checkpoints pause the cycle if DNA is damaged or chromosomes are not attached properly. [Page 2] [Page 3]\n\nWhen any of those safeguards fail, daughter cells can get the wrong number of chromosomes, which is why checkpoints and controlled separation matter.';
  }

  /* ---------- Explain: photosynthesis ---------- */

  function photoWhereAnswer() {
    return 'Photosynthesis happens in **chloroplasts** and has two linked stages in different places: [Page 1] [Page 2]\n\n- **Light-dependent reactions:** in the **thylakoid membranes**, where chlorophyll and photosystems absorb light and make ATP and NADPH.\n- **Calvin cycle:** in the **stroma**, the fluid around the thylakoids, where CO₂ is fixed into sugar using that ATP and NADPH.\n\nThe overall summary is **6 CO₂ + 6 H₂O + light → C₆H₁₂O₆ + 6 O₂**.';
  }

  function photoCouplingAnswer() {
    return 'The two stages are a loop: the **light reactions** in the thylakoid membranes make **ATP and NADPH** and release **oxygen**; the **Calvin cycle** in the stroma spends that ATP and NADPH to fix CO₂ into sugar and returns **ADP, NADP⁺, and phosphate** for the light reactions to recharge. [Page 1] [Page 2]\n\nThat is why the Calvin cycle stops quickly in the dark even though it does not use light directly: it runs out of ATP and NADPH. If CO₂ is scarce, the Calvin cycle slows while the light reactions may still produce oxygen.';
  }

  function photoLightAnswer() {
    return 'The **light-dependent reactions** take place in the **thylakoid membranes**. [Page 1]\n\n- Chlorophyll in **photosystem II** absorbs light and excites electrons.\n- Water is split to replace those electrons, releasing **oxygen** as a byproduct and protons inside the thylakoid.\n- Electrons travel down an electron transport chain to **photosystem I**, which uses light again to reduce NADP⁺ to **NADPH**.\n- The proton gradient powers **ATP synthase**, producing **ATP**.\n\nSo the light reactions make **ATP and NADPH**, release oxygen, and store energy — they do not make sugar directly. Those energy carriers head into the stroma for the Calvin cycle. [Page 1] [Page 2]';
  }

  function photoCalvinAnswer() {
    return 'The **Calvin cycle** takes place in the **stroma** and uses ATP and NADPH from the light reactions to fix carbon dioxide into carbohydrate. [Page 2]\n\n- **Carbon fixation:** **RuBisCO** attaches CO₂ to a five-carbon sugar (RuBP).\n- **Reduction:** ATP and NADPH convert the resulting three-carbon molecules into **G3P**, a three-carbon sugar phosphate.\n- Some G3P leaves the cycle to build **glucose** and other sugars; the rest regenerates RuBP using more ATP.\n\nBecause it spends ATP and NADPH, the cycle stops quickly in the dark. Without CO₂, carbon fixation — and therefore sugar production — slows. [Page 2] [Page 3]';
  }

  function photoLimitingAnswer() {
    return 'When one factor is in short supply, it limits the rate of photosynthesis: the main ones are **light intensity, carbon dioxide concentration, and temperature**. [Page 3]\n\nWith plenty of light and water but low CO₂, the **Calvin cycle** has little carbon to fix, so sugar production slows even though the light reactions can keep making ATP and NADPH and releasing oxygen. [Page 2] [Page 3]\n\nStomata and guard cells matter here too: stomata let CO₂ in, but opening them also loses water vapor, so plants balance carbon gain against water loss.';
  }

  function photoCompareAnswer() {
    return 'Photosynthesis and cellular respiration are related but opposite in energy flow: [Page 3]\n\n- **Photosynthesis** (chloroplasts) stores energy in glucose and releases oxygen, using light, CO₂, and water.\n- **Cellular respiration** (mitochondria) breaks down glucose and releases energy as ATP, producing CO₂ and water.\n\nIn plants, mitochondria carry out respiration in both light and dark, while chloroplasts carry out photosynthesis only when light is available. The two processes recycle each other\'s gases.';
  }

  function photoFollowUpAnswer() {
    return 'Keep the two locations paired in your mind: **thylakoid membranes** for the light reactions, **stroma** for the Calvin cycle. [Page 1] [Page 2]\n\nThe light reactions convert light energy into **ATP and NADPH** and release oxygen by splitting water. The Calvin cycle spends ATP and NADPH to fix CO₂ via RuBisCO and build G3P, which becomes glucose. If you remember the energy carriers and where each stage happens, most follow-ups follow from that.';
  }

  function photoOverviewAnswer() {
    return 'Photosynthesis converts light energy into chemical energy stored in glucose: **6 CO₂ + 6 H₂O + light → C₆H₁₂O₆ + 6 O₂**. It happens in **chloroplasts** in two linked stages: [Page 1] [Page 2]\n\n- **Light-dependent reactions (thylakoid membranes):** chlorophyll absorbs light, water is split and releases oxygen, and electron transport produces **ATP and NADPH**.\n- **Calvin cycle (stroma):** **RuBisCO** fixes CO₂ into a five-carbon sugar, and ATP and NADPH convert the product into **G3P**, which builds glucose and other sugars.\n\nLight reactions supply ATP and NADPH; the Calvin cycle returns ADP, NADP⁺, and phosphate to be recharged.';
  }

  /* ---------- Explain: how learning works ---------- */

  function learningOverviewAnswer() {
    return 'Your notes describe several evidence-based study strategies that work best together: [Page 1] [Page 2] [Page 3]\n\n- **Retrieval practice:** close the book and recall ideas from memory; effortful recall strengthens the memory more than rereading.\n- **Spaced practice:** spread short sessions across days instead of cramming, so each return requires effortful retrieval.\n- **Interleaving:** mix related topics or problem types within a session to practice choosing the right strategy.\n- **Elaboration and the Feynman technique:** ask how and why, and explain ideas in simple language as if teaching someone new.\n- **Metacognition:** check what you actually know and rate confidence honestly after quiz answers.\n\nA simple routine: read once, close the book, write the main ideas from memory, then check your notes and target the gaps.';
  }

  function retrievalAnswer() {
    return '**Retrieval practice** is pulling information out of memory rather than putting it in again — closed-book recall, practice questions, and self-testing. It strengthens memory more than rereading or highlighting, an effect called the **testing effect**. [Page 1]\n\nWhy does it work? Each effortful recall changes the memory and makes the path to it stronger and easier to use later. When recall fails and feedback follows, that failure shows exactly what needs another pass. Re-reading feels fluent, but that familiarity can be an **illusion of knowing**. [Page 1]\n\nA practical version: read a section once, close the book, write the main ideas from memory, then check your notes and correct gaps in a different color.';
  }

  function spacingAnswer() {
    return '**Spaced practice** distributes study sessions over time instead of massing them in one block. Each time you return after a delay, you have to retrieve the material again, which strengthens long-term memory and slows forgetting. [Page 2]\n\nSpacing feels harder than cramming because each session starts with some forgetting — and that effort is the point. It also pairs well with **sleep**, because memories are consolidated between sessions. [Page 2]\n\nA simple plan: schedule short retrieval sessions on separate days rather than one long rereading block.';
  }

  function interleavingAnswer() {
    return '**Interleaving** means mixing related topics or problem types within a study session instead of practicing one kind in a long block. [Page 2]\n\nFor example, alternate quadratic, cell-division, and photosynthesis questions. Interleaving helps you practice **choosing the right strategy** for each problem, though it feels less fluent than blocked practice. Together with spacing, it is a **desirable difficulty**: short-term performance may look worse while long-term retention and transfer improve. [Page 2]';
  }

  function elaborationAnswer() {
    return '**Elaboration** means asking how and why, connecting new ideas to what you already know, and explaining them in your own words. [Page 3]\n\nThe **Feynman technique** combines retrieval and elaboration: [Page 3]\n\n1. Choose a concept and explain it simply, as if teaching someone new.\n2. Notice where the explanation gets fuzzy or relies on jargon.\n3. Return to the source to close those gaps, then explain it again.\n\nTeaching from memory exposes gaps that rereading can hide.';
  }

  function metacognitionAnswer() {
    return '**Metacognition** is monitoring what you actually know. After a quiz question, rate your confidence honestly: a lucky guess marked Confident is overconfidence, while a correct answer you can justify is durable knowledge. [Page 3]\n\nUse errors as diagnostic information, not as a verdict on ability. In this demo\'s Quiz Me mode, the confidence buttons work the same way: mark yourself **Confident** after a correct answer and that concept is collected in the session summary. [Page 3]';
  }

  function learningPlanAnswer() {
    return 'A practical weekly plan from your notes: [Page 2] [Page 3]\n\n1. Schedule **short retrieval sessions on separate days** instead of one long reread.\n2. **Mix topics** (interleave) so you practice choosing the right approach.\n3. Explain the hardest idea **aloud from memory**, then check your notes.\n4. Use **feedback** after recall attempts to target gaps, and rate confidence honestly.\n5. Protect **sleep**, which supports consolidation between sessions.\n\nCopying or highlighting alone is usually a weak use of study time; effortful recall and explanation do more.';
  }

  function learningFollowUpAnswer() {
    return 'Connect the strategies to one idea: **make your brain work to retrieve and rebuild the material**. Retrieval practice, spacing, and interleaving all add effortful recall; elaboration and the Feynman technique add explanation and connections; metacognition checks whether the memory is actually there. [Page 1] [Page 2] [Page 3]\n\nIf you only remember one routine, use this: read once, close the book, write the main ideas from memory, then check your notes and correct the gaps.';
  }

  /* ---------- Explain: optional sample documents ---------- */

  function respirationAnswer(query, prior) {
    const q = query.toLowerCase();
    const follow = prior.length > 0;
    if (/glycolysis|cytoplasm|pyruvate/.test(q)) {
      return '**Glycolysis** takes place in the **cytoplasm**. It splits one six-carbon glucose into two three-carbon **pyruvate** molecules, produces a small amount of **ATP**, and does **not** require oxygen. It also produces **NADH**, which carries electrons to later stages. [Page 1]\n\nWhen oxygen is available, pyruvate enters the mitochondrial matrix for the Krebs cycle and electron transport chain. Without oxygen, cells use fermentation to regenerate NAD⁺ so glycolysis can continue.';
    }
    if (/krebs|citric/.test(q)) {
      return 'The **Krebs cycle** (citric acid cycle) takes place in the **mitochondrial matrix** after pyruvate is converted to acetyl-CoA. It breaks down acetyl-CoA and produces **NADH, FADH₂, ATP, and carbon dioxide**. [Page 1]\n\nThe NADH and FADH₂ carry electrons to the electron transport chain on the inner mitochondrial membrane, where ATP synthase makes most of the cell\'s ATP.';
    }
    if (/electron transport|oxidative|atp synthase|proton/.test(q)) {
      return 'The **electron transport chain** sits on the inner mitochondrial membrane. It uses electrons from **NADH and FADH₂** to pump protons, creating a gradient. **ATP synthase** uses that gradient to make most of the cell\'s ATP, and **oxygen** is the final electron acceptor, becoming water. [Page 1]\n\nWithout oxygen, the chain cannot run and cells rely on fermentation instead.';
    }
    if (/fermentation|lactic|anaerobic|without oxygen/.test(q)) {
      return 'Without oxygen, cells use **fermentation** to regenerate **NAD⁺** so glycolysis can continue. **Lactic acid fermentation** occurs in muscles; **alcoholic fermentation** occurs in yeast. [Page 1]\n\nFermentation yields far less ATP than aerobic respiration because the electron transport chain does not run.';
    }
    if (follow && !/respiration|mitochondri|atp|oxygen/.test(q)) {
      return 'Adding to the last answer: respiration moves electrons from glucose to carriers (NADH and FADH₂) and finally to oxygen. The resulting proton gradient powers ATP synthase, which is why oxygen matters so much for efficient ATP production. [Page 1]';
    }
    return '**Cellular respiration** releases energy from glucose in three stages: [Page 1]\n\n- **Glycolysis (cytoplasm):** splits glucose into two pyruvate, makes a little ATP, produces NADH, and does not need oxygen.\n- **Krebs cycle (mitochondrial matrix):** breaks down acetyl-CoA, producing NADH, FADH₂, ATP, and CO₂.\n- **Electron transport chain (inner mitochondrial membrane):** uses electrons from NADH and FADH₂ to pump protons; ATP synthase makes most ATP, and oxygen becomes water.\n\nWithout oxygen, cells switch to fermentation, which yields far less ATP.';
  }

  function trigAnswer(query, prior) {
    const q = query.toLowerCase();
    const follow = prior.length > 0;
    if (/pythagorean|sin²|sin\^?2|cos²|cos\^?2|unit circle|sin²θ/.test(q)) {
      return 'The **Pythagorean identity** is **sin²θ + cos²θ = 1**. It follows from the unit circle, where the point (cos θ, sin θ) lies on x² + y² = 1. [Page 1]\n\nDividing by cos²θ gives **1 + tan²θ = sec²θ**, and dividing by sin²θ gives **1 + cot²θ = csc²θ**. These are the most common identities to reach for when simplifying a trig expression.';
    }
    if (/solve|factor|2\s*sin/.test(q)) {
      return 'To solve **2 sin θ cos θ = sin θ** on [0, 2π), move terms to one side and factor: [Page 1]\n\n1. 2 sin θ cos θ − sin θ = 0.\n2. sin θ (2 cos θ − 1) = 0.\n3. So sin θ = 0, giving θ = 0 and θ = π; or cos θ = 1/2, giving θ = π/3 and θ = 5π/3.\n\nDo not divide both sides by sin θ, because that would lose the solutions where sin θ = 0.';
    }
    if (/double[- ]angle/.test(q)) {
      return 'The **double-angle identities** are: [Page 1]\n\n- **sin 2θ = 2 sin θ cos θ**\n- **cos 2θ = cos²θ − sin²θ = 1 − 2 sin²θ = 2 cos²θ − 1**\n\nThe three forms of cos 2θ are equivalent by the Pythagorean identity sin²θ + cos²θ = 1. Choose the form that matches the other terms in your expression.';
    }
    if (follow && !/trig|identit|sin|cos|tan|θ/.test(q)) {
      return 'Adding to the last answer: rewrite everything in sine and cosine, or look for a Pythagorean pattern. The core identity sin²θ + cos²θ = 1 and the double-angle formulas solve most simplification problems. [Page 1]';
    }
    return 'Your reference sheet centers on these identities: [Page 1]\n\n- **Pythagorean:** sin²θ + cos²θ = 1, plus 1 + tan²θ = sec²θ and 1 + cot²θ = csc²θ.\n- **Reciprocal:** csc θ = 1/sin θ, sec θ = 1/cos θ, cot θ = 1/tan θ.\n- **Quotient:** tan θ = sin θ / cos θ and cot θ = cos θ / sin θ.\n- **Double-angle:** sin 2θ = 2 sin θ cos θ and cos 2θ = cos²θ − sin²θ = 1 − 2 sin²θ = 2 cos²θ − 1.\n\nWhen simplifying, rewrite in sine and cosine first or factor to reveal a Pythagorean pattern.';
  }

  /* ---------- Explain dispatch + fallback ---------- */

  function quadraticAnswer(query, prior) {
    const q = query.toLowerCase();
    const follow = prior.length > 0;
    const example = /(?:-|−)\s*2\s*\(\s*x\s*[-−]\s*3\s*\)\s*(?:\^\s*2|²)\s*\+\s*8/.test(q)
      || (/8/.test(q) && /x\s*=\s*3/.test(q) && /(max|maximum)/.test(q))
      || /\(\s*3\s*,\s*8\s*\)/.test(q);
    if (example) return confirmExampleAnswer();
    if (/discriminant|quadratic formula/.test(q)) return discriminantAnswer();
    if (/complet(?:e|ing) the square/.test(q)) return completingSquareAnswer();
    if (/(factor|solve|roots?|x-intercepts?)/.test(q) && !/vertex|maximum|minimum/.test(q)) return rootsAnswer();
    if (follow) {
      if (/\bwhy\b|\bhow\b.*\b(work|know|tell)\b|\bprove\b|\bsquare/.test(q)) return vertexWhyAnswer();
      if (/\bsign\b|\bnegative\b|\bpositive\b|\bleading\b|\ba\s*=/.test(q)) return signOfAAnswer();
      if (/\brange\b|\bdomain\b|\baxis\b/.test(q)) return domainRangeAnswer();
      return quadraticBridgeAnswer();
    }
    return vertexFormBaseAnswer();
  }

  function cellAnswer(query, prior) {
    const q = query.toLowerCase();
    const follow = prior.length > 0;
    if (/condens|tangle|accurate|compact/.test(q)) return cellCondenseAnswer();
    if (/checkpoint|cyclin|cdk|cancer|apoptosis|\bg1\b|\bg2\b|spindle assembly/.test(q)) return cellCheckpointAnswer();
    if (/replicat|\bs phase\b|dna.*cop|copy.*dna/.test(q)) return cellReplicationAnswer();
    if (/binary fission|bacteri/.test(q)) return cellBinaryAnswer();
    if (/stage|prophase|metaphase|anaphase|telophase|cytokinesis|order|mitosis/.test(q)) return cellStagesAnswer();
    if (follow) return cellFollowUpAnswer();
    return cellOverviewAnswer();
  }

  function photosynthesisAnswer(query, prior) {
    const q = query.toLowerCase();
    const follow = prior.length > 0;
    if ((/light/.test(q) && /calvin|stroma/.test(q)) || /connect|couple|link|both stages|relationship/.test(q)) return photoCouplingAnswer();
    if (/limiting|shortage|low (?:co2|co₂)|carbon dioxide.*(?:low|short|scarce)|plenty of light.*(?:shortage|low)/.test(q)) return photoLimitingAnswer();
    if (/compare|respiration|mitochondri/.test(q)) return photoCompareAnswer();
    if (/light|thylakoid|photosystem|chlorophyll|oxygen|water|nadph|atp/.test(q)) return photoLightAnswer();
    if (/calvin|stroma|rubisco|carbon fix|sugar|glucose/.test(q)) return photoCalvinAnswer();
    if (/where|location|happen|chloroplast/.test(q)) return photoWhereAnswer();
    if (follow) return photoFollowUpAnswer();
    return photoOverviewAnswer();
  }

  function learningAnswer(query, prior) {
    const q = query.toLowerCase();
    const follow = prior.length > 0;
    if (/retriev|testing effect|active recall|reread|highlight/.test(q)) return retrievalAnswer();
    if (/spac|forgetting|cram|massed/.test(q)) return spacingAnswer();
    if (/interleav|mix.*topic|blocked practice/.test(q)) return interleavingAnswer();
    if (/feynman|elaborat|own words|teach/.test(q)) return elaborationAnswer();
    if (/metacognit|confidence|monitor|know you know/.test(q)) return metacognitionAnswer();
    if (/plan|routine|strategy|weekly|schedule/.test(q)) return learningPlanAnswer();
    if (follow) return learningFollowUpAnswer();
    return learningOverviewAnswer();
  }

  function buildTopicExplanation(topic, query, prior, info) {
    if (topic === 'quadratic') return quadraticAnswer(query, prior, info);
    if (topic === 'cell') return cellAnswer(query, prior, info);
    if (topic === 'photosynthesis') return photosynthesisAnswer(query, prior, info);
    if (topic === 'learning') return learningAnswer(query, prior, info);
    if (topic === 'respiration') return respirationAnswer(query, prior);
    if (topic === 'trig') return trigAnswer(query, prior);
    return retrievalFallbackAnswer(query, { hits: [], terms: [], usedChars: 0 });
  }

  function retrievalFallbackAnswer(query, retrieval) {
    if (!retrieval.hits.length) {
      return 'I couldn\'t find a relevant passage for that in your current library. Try rephrasing with a more specific key term, or add study materials in Setup.\n\nThe demo\'s full scripted explanations cover the bundled sample topics — cell division, quadratic functions, photosynthesis, and how learning works — plus two optional sample documents. Library search still works on files and notes you add.';
    }
    const hits = retrieval.hits.slice(0, 2);
    const quotes = hits.map((hit) => {
      const plain = hit.text.replace(/\s+/g, ' ').trim();
      const excerpt = plain.length > 380 ? `${plain.slice(0, 380).trim()}…` : plain;
      return `**${hit.title}** — ${hit.location}\n\n${excerpt}\n\n[Source: ${hit.title}, ${hit.location}]`;
    }).join('\n\n');
    return `I\'m the local scripted tutor, so I can\'t reason freely over arbitrary new material. Here is the closest passage from your library for that question:\n\n${quotes}\n\nIf you\'re asking about one of the bundled sample topics — cell division, quadratic functions, photosynthesis, or how learning works — try naming that topic. Search can still find and quote notes you add, but the full scripted explanations are limited to the bundled topics.`;
  }

  function explainAnswerFrom(query, priorMessages, retrieval, infoOverride) {
    const recent = priorMessages.slice(-6).map((m) => m.text).join('\n');
    const info = infoOverride || detectTopicContext(query, [query, recent].filter(Boolean).join('\n'));
    if (info && docExists(TOPICS[info.topic].docId)) {
      return { text: buildTopicExplanation(info.topic, query, priorMessages, info), label: null };
    }
    return {
      text: retrievalFallbackAnswer(query, retrieval),
      label: retrieval.hits.length ? 'Local retrieval fallback' : null
    };
  }

  function buildTutorAnswer({ mode, query, priorMessages, retrieval, image }) {
    if (mode === 'grade') {
      if (image && image.kind === 'file') {
        return { text: customWorksheetNotice(retrieval), label: 'Demo limitation' };
      }
      if (priorMessages.length === 0) {
        return { text: sampleGradeAnswer(), label: 'Sample worksheet' };
      }
      if (/step\s*3|opens?\s+upward|sign|wrong|mistake|flip/.test(query.toLowerCase())) {
        return { text: gradeFollowUpSign(), label: 'Sample worksheet follow-up' };
      }
      return explainAnswerFrom(query, priorMessages, retrieval);
    }
    if (mode === 'feynman') {
      const recent = priorMessages.slice(-6).map((m) => m.text).join('\n');
      const info = detectTopicContext(query, [query, recent].filter(Boolean).join('\n'));
      return feynmanAnswer(query, priorMessages, retrieval, info);
    }
    return explainAnswerFrom(query, priorMessages, retrieval);
  }

  /* ---------- Feynman rubric (local scripted) ---------- */

  const FEYNMAN_RUBRICS = {
    cell: {
      keywords: [
        { label: 'Chromosomes condense before division', re: /condens/i },
        { label: 'Condensing keeps long DNA from tangling', re: /tangl|compact|package|break/i },
        { label: 'Sister chromatids are joined at a centromere', re: /centromere|sister chromatid|chromatid/i },
        { label: 'The spindle attaches and pulls chromosomes', re: /spindle|pull/i },
        { label: 'Sister chromatids separate during anaphase', re: /separat|segregat|anaphase/i },
        { label: 'Mitosis produces two daughter cells', re: /daughter cell|two cells|mitosis/i },
        { label: 'DNA is copied before mitosis (S phase / interphase)', re: /dna|replicat|interphase|s phase/i },
        { label: 'Checkpoints verify the cell is ready', re: /checkpoint|g1|g2|cyclin|cdk/i }
      ],
      misconceptions: [
        { re: /condens\w*[^.]{0,40}after mitosis/i, note: 'Chromosomes condense during prophase, before they are separated in mitosis — not after.' },
        { re: /(?:sister chromatids|chromatids)[^.]{0,30}separat\w*[^.]{0,25}prophase/i, note: 'Sister chromatids separate in anaphase, not prophase; prophase is when chromosomes condense.' },
        { re: /spindle[^.]{0,30}(?:breaks? down|destroys?)[^.]{0,20}chromosom/i, note: 'The spindle does not break down chromosomes; it pulls sister chromatids apart at their centromeres.' }
      ],
      next: [
        'Explain why condensing chromosomes prevents tangling during anaphase. [Page 1] [Page 2]',
        'Describe what the G2 checkpoint checks before mitosis begins. [Page 2]',
        'Compare mitosis with binary fission in one or two sentences. [Page 3]'
      ]
    },
    photosynthesis: {
      keywords: [
        { label: 'Light energy is converted into chemical energy', re: /light/i },
        { label: 'Chloroplasts are the site of photosynthesis', re: /chloroplast/i },
        { label: 'Light reactions happen in the thylakoid membranes', re: /thylakoid/i },
        { label: 'The Calvin cycle happens in the stroma', re: /calvin|stroma/i },
        { label: 'RuBisCO fixes carbon dioxide', re: /rubisco|carbon fix/i },
        { label: 'ATP carries energy between stages', re: /\batp\b/i },
        { label: 'NADPH carries electrons / reducing power', re: /\bnadph\b/i },
        { label: 'Carbon dioxide is the carbon source', re: /carbon dioxide|\bco2\b|co₂/i },
        { label: 'Water is split and oxygen is released', re: /oxygen|split|water/i },
        { label: 'Sugar or glucose is the final product', re: /sugar|glucose|g3p|carbohydrate/i }
      ],
      misconceptions: [
        { re: /calvin (?:cycle )?(?:happens|occurs|takes place) in (?:the )?thylakoid/i, note: 'The Calvin cycle occurs in the stroma, not the thylakoid membranes.' },
        { re: /light[- ](?:dependent )?reactions? (?:happen|occur|take place) in (?:the )?stroma/i, note: 'The light-dependent reactions occur in the thylakoid membranes, not the stroma.' },
        { re: /light reactions? (?:make|produce|build)s? (?:sugar|glucose)/i, note: 'The light reactions make ATP and NADPH (and release oxygen); the Calvin cycle builds sugar.' }
      ],
      next: [
        'Explain how the light reactions and Calvin cycle recycle ATP, NADPH, ADP, and NADP⁺. [Page 2]',
        'Describe what happens to sugar production when CO₂ is scarce but light is plentiful. [Page 2] [Page 3]'
      ]
    },
    quadratic: {
      keywords: [
        { label: 'Vertex form is y = a(x − h)² + k', re: /vertex form|a\s*\(\s*x\s*[-−]/i },
        { label: 'The vertex is (h, k)', re: /vertex|\(\s*h\s*,\s*k\s*\)/i },
        { label: 'The squared term is never negative', re: /squar/i },
        { label: 'The graph is a parabola', re: /parabola/i },
        { label: 'The sign of a sets the opening direction', re: /leading coefficient|sign of a|opens?\s+(?:up|down)|negative|positive|a\s*<\s*0|a\s*>\s*0/i },
        { label: 'A downward parabola gives a maximum at k', re: /max(?:imum)?|largest|greatest/i },
        { label: 'An upward parabola gives a minimum at k', re: /min(?:imum)?|smallest/i },
        { label: 'The axis of symmetry is x = h', re: /axis of symmetry|x\s*=\s*h/i },
        { label: 'The range depends on the vertex and sign of a', re: /range|domain|y\s*[≤<]=?/i }
      ],
      misconceptions: [
        { re: /opens?\s+upward[^.]{0,40}(?:maximum|max\b)|(?:maximum|max\b)[^.]{0,40}opens?\s+upward/i, note: 'An upward-opening parabola (a > 0) has a minimum, not a maximum. A maximum requires a < 0 and downward opening.' },
        { re: /a\s*=\s*[-−]\s*\d[^.]{0,40}opens?\s+upward/i, note: 'A negative value of a makes the parabola open downward, not upward.' }
      ],
      next: [
        'Explain why (x − 3)² ≥ 0 proves that y = −2(x − 3)² + 8 can never exceed 8. [Page 3]',
        'For y = −2(x − 3)² + 8, state the domain and range, and explain each. [Page 1]',
        'Describe how to find the vertex from standard form y = ax² + bx + c. [Page 1]'
      ]
    },
    learning: {
      keywords: [
        { label: 'Retrieval practice means recalling from memory', re: /retriev|recall|testing effect|self-test/i },
        { label: 'Retrieval takes effort, and that effort strengthens memory', re: /effort|harder|struggl|difficult/i },
        { label: 'Retrieval builds durable long-term memory', re: /memory|remember|retention|forget|durable/i },
        { label: 'Spacing spreads sessions over time', re: /spac|over time|separate days|delay/i },
        { label: 'Interleaving mixes related topics', re: /interleav|mix(?:ing)? (?:topics|problems)|alternat/i },
        { label: 'Elaboration connects ideas by asking how and why', re: /elaborat|connect|why.*how|how.*why/i },
        { label: 'The Feynman technique explains ideas simply in your own words', re: /feynman|own words|teach|simple/i },
        { label: 'Feedback or checking notes corrects gaps', re: /feedback|check (?:your )?notes|correct.*gap|gap/i },
        { label: 'Metacognition monitors what you actually know', re: /metacognit|confidence|monitor/i },
        { label: 'Sleep consolidates memory between sessions', re: /sleep|consolidat/i }
      ],
      misconceptions: [
        { re: /rereading[^.]{0,50}(?:better|more effective|best)[^.]{0,30}(?:retriev|recall|testing)/i, note: 'Rereading feels fluent but is weaker than effortful retrieval practice for durable memory.' },
        { re: /(?:cramming|massed practice)[^.]{0,40}(?:better|best|more effective)[^.]{0,30}spac/i, note: 'Cramming can lift short-term performance, but spacing produces more durable long-term memory.' },
        { re: /interleav\w*[^.]{0,30}(?:same topic|one topic)[^.]{0,20}(?:block|session)/i, note: 'Interleaving mixes related topics; studying one topic in a long block is blocked practice.' }
      ],
      next: [
        'Explain why rereading feels effective even when it is weaker than retrieval practice. [Page 1]',
        'Design a short weekly plan that combines spacing, interleaving, and the Feynman technique. [Page 2] [Page 3]',
        'Describe how honest confidence ratings after quiz questions support metacognition. [Page 3]'
      ]
    },
    respiration: {
      keywords: [
        { label: 'Glycolysis splits glucose into pyruvate in the cytoplasm', re: /glycolysis|pyruvate|cytoplasm/i },
        { label: 'Glycolysis does not require oxygen', re: /glycolysis[^.]{0,60}(?:not|no|without) (?:require|need) oxygen|does not require oxygen|without oxygen/i },
        { label: 'The Krebs cycle occurs in the mitochondrial matrix', re: /krebs|citric|matrix/i },
        { label: 'The Krebs cycle releases carbon dioxide and electron carriers', re: /carbon dioxide|\bco2\b|nadh|fadh/i },
        { label: 'The electron transport chain sits on the inner mitochondrial membrane', re: /electron transport|inner mitochondrial|inner membrane/i },
        { label: 'Electron transport pumps protons and powers ATP synthase', re: /proton|gradient|atp synthase/i },
        { label: 'Oxygen is the final electron acceptor', re: /oxygen.*(?:accept|water)|final electron/i },
        { label: 'Fermentation regenerates NAD⁺ without oxygen', re: /fermentation|lactic|alcoholic|anaerobic/i }
      ],
      misconceptions: [
        { re: /glycolysis[^.]{0,50}(?:requires|needs) oxygen/i, note: 'Glycolysis does not require oxygen; it occurs in the cytoplasm and is followed by fermentation when oxygen is absent.' },
        { re: /glycolysis[^.]{0,40}(?:mitochondri|matrix)/i, note: 'Glycolysis occurs in the cytoplasm, not in the mitochondrial matrix.' }
      ],
      next: [
        'Explain why oxygen is needed for the electron transport chain to keep running. [Page 1]',
        'Compare ATP yield and location of glycolysis, the Krebs cycle, and oxidative phosphorylation. [Page 1]'
      ]
    },
    trig: {
      keywords: [
        { label: 'sin²θ + cos²θ = 1 comes from the unit circle', re: /sin²|sin\^?2|cos²|cos\^?2|unit circle/i },
        { label: 'The point (cos θ, sin θ) lies on x² + y² = 1', re: /cos\s*θ|sin\s*θ|x²\s*\+\s*y²|point/i },
        { label: 'Dividing the identity gives tangent and secant forms', re: /tan|sec|csc|cot/i },
        { label: 'Reciprocal identities relate sin/csc, cos/sec, tan/cot', re: /reciprocal|1\s*\/\s*(?:sin|cos|tan)|1\s*\/\s*(?:csc|sec|cot)/i },
        { label: 'Quotient identities rewrite tangent and cotangent', re: /quotient|sin\s*θ\s*\/\s*cos|cos\s*θ\s*\/\s*sin/i },
        { label: 'Double-angle identities express sin 2θ or cos 2θ', re: /double[- ]angle|sin\s*2\s*θ|cos\s*2\s*θ|2\s*sin\s*θ\s*cos\s*θ/i },
        { label: 'Rewriting in sine and cosine or factoring simplifies expressions', re: /rewrite|factor|pythagorean pattern|simplif/i }
      ],
      misconceptions: [
        { re: /sin²θ\s*\+\s*cos²θ\s*=\s*(?!1\b)\d+/i, note: 'The Pythagorean identity is sin²θ + cos²θ = 1 for every angle.' },
        { re: /divide both sides by sin θ without (?:checking|noting)|cancel sin θ/i, note: 'Dividing by sin θ can discard valid solutions where sin θ = 0; factor instead.' }
      ],
      next: [
        'Use sin²θ + cos²θ = 1 to derive 1 + tan²θ = sec²θ. [Page 1]',
        'Explain why you should factor rather than divide by sin θ when solving 2 sin θ cos θ = sin θ. [Page 1]'
      ]
    }
  };

  function feynmanGenericAnswer(cleaned, retrieval, words) {
    const cleanedTokens = new Set(tokenizeWords(cleaned).map(stem));
    const matchedTerms = retrieval.terms.filter((term) => cleanedTokens.has(stem(term)));
    const ratio = retrieval.terms.length ? matchedTerms.length / retrieval.terms.length : 0;
    let score = Math.round(32 + 38 * ratio + Math.min(20, words / 8));
    score = clamp(score, 18, 96);

    const understood = [];
    if (matchedTerms.length) {
      understood.push(`- Your explanation connects to these key terms from the retrieved notes: ${matchedTerms.slice(0, 7).join(', ')}.`);
    } else {
      understood.push(`- You wrote ${plural(words, 'word')} in your own words.`);
    }

    const missing = [];
    if (retrieval.terms.length) {
      const missingTerms = retrieval.terms.filter((term) => !cleanedTokens.has(stem(term))).slice(0, 5);
      if (missingTerms.length) {
        missing.push(`- Concepts from the matching notes that did not appear: ${missingTerms.join(', ')}.`);
      } else {
        missing.push('- Every key term from the matching notes appeared in your explanation.');
      }
    } else {
      missing.push('- No library excerpt matched this explanation, so the demo cannot compare it with your notes yet. Name the topic explicitly or add a matching note in Setup.');
    }
    missing.push('- The demo\'s structured Feynman rubric is scripted for the bundled sample topics; for added notes, this is a retrieval-overlap check rather than deep reasoning.');

    const next = retrieval.hits.length
      ? [
          `- Re-read the closest passage from **${retrieval.hits[0].title}** (${retrieval.hits[0].location}) and explain why it supports your answer.`,
          '- Add a concrete example and explain why it works, not just what happens.'
        ]
      : [
          '- Name the concept explicitly, then explain why it works and include a concrete example.',
          '- Add or select a note that covers the topic so the demo can retrieve matching excerpts.'
        ];

    const out = [
      `## Score: ${score}/100`,
      '## What you understand',
      understood.join('\n'),
      '## Missing concepts',
      missing.join('\n'),
      '## Misconceptions',
      '- None detected by the demo\'s scripted checks.',
      '## Try explaining this next',
      next.join('\n')
    ];
    return { text: out.join('\n\n'), label: 'Retrieval-overlap check' };
  }

  function feynmanAnswer(query, priorMessages, retrieval, info) {
    const cleaned = String(query || '').trim();
    const words = countWords(cleaned);
    if (info && docExists(TOPICS[info.topic].docId) && FEYNMAN_RUBRICS[info.topic]) {
      const rubric = FEYNMAN_RUBRICS[info.topic];
      const matched = rubric.keywords.filter((k) => k.re.test(cleaned));
      const missing = rubric.keywords.filter((k) => !k.re.test(cleaned));
      const coverage = matched.length / rubric.keywords.length;
      let score = Math.round(28 + 45 * coverage + Math.min(20, words / 8));
      if (words < 20) score = Math.min(score, 52);
      if (matched.length === 0) score = Math.min(score, 34);
      const misconceptions = rubric.misconceptions.filter((m) => m.re.test(cleaned)).map((m) => m.note);
      score = clamp(score - misconceptions.length * 8, 15, 98);

      const understood = matched.length
        ? matched.slice(0, 6).map((k) => `- ${k.label}`).join('\n')
        : `- Your explanation is a start (${plural(words, 'word')}), but it does not yet name the key ideas from the notes.`;
      const missingText = missing.length
        ? missing.slice(0, 5).map((k) => `- ${k.label}`).join('\n')
        : '- You covered the main ideas in the notes. Nice work.';
      const misconceptionText = misconceptions.length
        ? misconceptions.map((note) => `- ${note}`).join('\n')
        : '- None detected in your explanation.';

      const out = [
        `## Score: ${score}/100`,
        '## What you understand',
        understood,
        '## Missing concepts',
        missingText,
        '## Misconceptions',
        misconceptionText,
        '## Try explaining this next',
        rubric.next.map((item) => `- ${item}`).join('\n')
      ];
      return { text: out.join('\n\n'), label: null };
    }
    return feynmanGenericAnswer(cleaned, retrieval, words);
  }

  /* ---------- Exit overlay: normal challenge + Deep Focus ---------- */

  const CONFIDENCE_LABELS = { 1: 'Unsure', 2: 'Okay', 3: 'Confident' };
  const SUMMARY_REASONS = {
    completed: 'Timer finished naturally',
    emergency: 'Ended with emergency recovery ⌃⇧⌘L',
    'deep-exit': 'Deep Focus exit completed',
    'normal-exit': 'Ended early after the 32-character challenge',
    immediate: 'Ended immediately from the exit screen'
  };
  const TOUR_TARGETS = ['canvas', 'library', 'tutor', 'deepfocus', 'start'];

  function generateChallenge() {
    const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    const values = new Uint32Array(32);
    if (window.crypto && typeof window.crypto.getRandomValues === 'function') {
      window.crypto.getRandomValues(values);
    } else {
      for (let i = 0; i < values.length; i += 1) values[i] = Math.floor(Math.random() * 0xffffffff);
    }
    let out = '';
    for (let i = 0; i < values.length; i += 1) out += alphabet[values[i] % alphabet.length];
    return out;
  }

  function deepReflectionReady(overlay) {
    return reflectionWordCount(overlay.reflection) >= LIMITS.minReflectionWords
      && overlay.reflection.length <= LIMITS.maxReflectionChars;
  }

  function deepPassageReady(overlay) {
    return overlay.passage === PASSAGE;
  }

  function deepCanExit(overlay) {
    return Boolean(overlay && overlay.type === 'deep' && overlay.unlocked
      && deepReflectionReady(overlay) && deepPassageReady(overlay));
  }

  function normalCanExit(overlay) {
    return Boolean(overlay && overlay.type === 'normal' && overlay.entered === overlay.challenge);
  }

  function manualInputKind(target) {
    if (!target || !target.dataset) return '';
    const kind = target.dataset.input;
    return kind === 'reflection' || kind === 'passage' || kind === 'challenge' ? kind : '';
  }

  function sanitizePassageInput(raw) {
    // Matches the native field: printable ASCII only, no newlines/tabs, capped at the passage length.
    return String(raw ?? '').replace(/[^\x20-\x7E]/g, '').slice(0, PASSAGE.length);
  }

  function updateOverlayState() {
    const overlay = state.overlay;
    if (!overlay) return;
    const endBtn = $('[data-testid="end-early-btn"]', els.overlayRoot || document);
    if (overlay.type === 'deep') {
      if (!overlay.unlocked) return;
      const words = reflectionWordCount(overlay.reflection);
      const reflectionReady = deepReflectionReady(overlay);
      const passageReady = deepPassageReady(overlay);
      const reflectionInput = $('#reflection-input');
      const passageInput = $('#passage-input');
      const reflectionCount = $('[data-testid="reflection-count"]');
      const passageCount = $('[data-testid="passage-count"]');
      if (reflectionInput) reflectionInput.classList.toggle('is-ready', reflectionReady);
      if (passageInput) passageInput.classList.toggle('is-ready', passageReady);
      if (reflectionCount) {
        reflectionCount.textContent = `${words} / ${LIMITS.minReflectionWords} words`;
        reflectionCount.classList.toggle('is-ready', reflectionReady);
      }
      if (passageCount) {
        passageCount.textContent = `${overlay.passage.length} / ${PASSAGE.length} characters`;
        passageCount.classList.toggle('is-ready', passageReady);
      }
      const canExit = deepCanExit(overlay);
      if (endBtn) {
        endBtn.disabled = !canExit;
        endBtn.title = canExit
          ? 'Ends this Deep Focus session now. Saved progress is kept.'
          : 'Complete the cool-down, reflection, and exact passage first.';
      }
      return;
    }
    const ready = normalCanExit(overlay);
    const input = $('#challenge-input');
    const count = $('[data-testid="challenge-count"]');
    if (input) input.classList.toggle('is-ready', ready);
    if (count) {
      count.textContent = `${overlay.entered.length} / 32`;
      count.classList.toggle('is-ready', ready);
    }
    if (endBtn) {
      endBtn.disabled = !ready;
      endBtn.title = ready
        ? 'Ends this focus session now. Saved progress is kept.'
        : 'Type the characters above exactly to enable this button.';
    }
  }

  function deepOverlayHTML(overlay) {
    const sessionRemaining = formatClock(remainingSessionSeconds());
    const header = `
      <div class="exit-header">
        <span class="exit-header-icon">${icon('shield-lock')}</span>
        <div class="exit-header-copy">
          <h2 class="exit-title" id="exit-title">Deep Focus is on</h2>
          <p class="exit-sub"><span data-overlay-time>${sessionRemaining}</span> remaining in this session</p>
        </div>
      </div>`;

    if (!overlay.unlocked) {
      const remaining = cooldownRemaining(overlay);
      const elapsed = Math.max(0, LIMITS.cooldownSeconds - remaining);
      const pct = ((elapsed / LIMITS.cooldownSeconds) * 100).toFixed(2);
      return `
        <div class="exit-overlay is-deep" data-testid="exit-overlay">
          <div class="exit-dialog is-deep" role="dialog" aria-modal="true" aria-labelledby="exit-title" data-testid="exit-dialog">
            ${header}
            <div class="cooldown-card" data-testid="deep-cooldown">
              <div class="cooldown-time" data-testid="deep-cooldown-time">${formatCountdown(remaining)}</div>
              <div class="cooldown-label">Cool-down before the exit steps appear</div>
              <div class="cooldown-bar" data-testid="cooldown-progress" role="progressbar" aria-label="Cool-down progress" aria-valuemin="0" aria-valuemax="${LIMITS.cooldownSeconds}" aria-valuenow="${elapsed}"><i data-testid="deep-cooldown-bar" style="width: ${pct}%"></i></div>
              <p class="cooldown-copy">Take a breath. Ending this session early unlocks when the cool-down finishes, then you'll write a reflection and type a passage exactly.</p>
              <div class="req-box">
                <div class="req-row">${icon('pencil')}<span>Reflect in your own words (${LIMITS.minReflectionWords}+ words)</span></div>
                <div class="req-row">${icon('keyboard')}<span>Type the passage exactly — paste is disabled</span></div>
              </div>
            </div>
            <div class="exit-actions">
              <button class="btn btn-primary" type="button" data-action="return-to-study" data-testid="return-to-study-btn">Return to studying</button>
              <button class="btn btn-danger-ghost" type="button" data-action="end-early" data-testid="end-early-btn" disabled title="Complete the cool-down, reflection, and exact passage first.">End session early</button>
              <div class="exit-divider"></div>
              <p class="exit-caption">Emergency recovery: ⌃⇧⌘L while FocusLock is active. Force Quit and shutdown are never blocked.</p>
            </div>
          </div>
        </div>`;
    }

    const words = reflectionWordCount(overlay.reflection);
    const reflectionReady = deepReflectionReady(overlay);
    const passageReady = deepPassageReady(overlay);
    const canExit = deepCanExit(overlay);
    return `
      <div class="exit-overlay is-deep" data-testid="exit-overlay">
        <div class="exit-dialog is-deep" role="dialog" aria-modal="true" aria-labelledby="exit-title" data-testid="exit-dialog">
          ${header}
          <div class="exit-step">
            <div class="step-head"><span class="step-num">1</span><span class="step-title">Write a short reflection</span></div>
            <label class="sr-only" for="reflection-input">Reflection</label>
            <p class="step-prompt" id="reflection-prompt">Why do you want to stop right now, and what will you do when you return to your work?</p>
            <textarea id="reflection-input" class="manual-field${reflectionReady ? ' is-ready' : ''}" data-input="reflection" data-testid="reflection-input" rows="4" maxlength="${LIMITS.maxReflectionChars}" placeholder="Write at least ${LIMITS.minReflectionWords} words…" autocomplete="off" spellcheck="true" aria-describedby="reflection-prompt reflection-count">${esc(overlay.reflection)}</textarea>
            <div class="manual-entry-note">
              <span>Manual entry · paste disabled · ${formatNumber(LIMITS.maxReflectionChars)} character max</span>
              <span class="count${reflectionReady ? ' is-ready' : ''}" data-testid="reflection-count">${words} / ${LIMITS.minReflectionWords} words</span>
            </div>
          </div>
          <div class="exit-step">
            <div class="step-head"><span class="step-num">2</span><span class="step-title">Type the passage exactly</span></div>
            <div class="passage-display" id="deep-passage" data-testid="deep-passage" aria-label="Passage to type">${esc(PASSAGE)}</div>
            <label class="sr-only" for="passage-input">Typed passage</label>
            <textarea id="passage-input" class="manual-field${passageReady ? ' is-ready' : ''}" data-input="passage" data-testid="passage-input" rows="4" maxlength="${PASSAGE.length}" placeholder="Type the passage here…" autocomplete="off" autocorrect="off" autocapitalize="off" spellcheck="false">${esc(overlay.passage)}</textarea>
            <div class="manual-entry-note">
              <span>Manual entry · paste disabled</span>
              <span class="count${passageReady ? ' is-ready' : ''}" data-testid="passage-count">${overlay.passage.length} / ${PASSAGE.length} characters</span>
            </div>
          </div>
          <p class="paste-warning" data-testid="paste-warning" role="alert" hidden>${icon('alert')}<span>Paste and drag-drop are disabled during the Deep Focus exit. Type the reflection and passage yourself.</span></p>
          <div class="exit-actions">
            <button class="btn btn-primary" type="button" data-action="return-to-study" data-testid="return-to-study-btn">Return to studying</button>
            <button class="btn btn-danger-ghost" type="button" data-action="end-early" data-testid="end-early-btn" ${canExit ? '' : 'disabled'} title="${canExit ? 'Ends this Deep Focus session now. Saved progress is kept.' : 'Complete the cool-down, reflection, and exact passage first.'}">End session early</button>
            <div class="exit-divider"></div>
            <p class="exit-caption">Emergency recovery: ⌃⇧⌘L while FocusLock is active. Force Quit and shutdown are never blocked.</p>
          </div>
        </div>
      </div>`;
  }

  function normalOverlayHTML(overlay) {
    const ready = normalCanExit(overlay);
    return `
      <div class="exit-overlay is-normal" data-testid="exit-overlay">
        <div class="exit-dialog is-normal" role="dialog" aria-modal="true" aria-labelledby="exit-title" data-testid="exit-dialog">
          <div class="exit-header">
            <span class="exit-header-icon">${icon('lock-open')}</span>
            <div class="exit-header-copy">
              <h2 class="exit-title" id="exit-title">Leave your focus session?</h2>
              <p class="exit-sub"><span data-overlay-time>${formatClock(remainingSessionSeconds())}</span> remaining</p>
            </div>
          </div>
          <p class="normal-instructions">Take a moment. If you still want to leave, type the characters below.</p>
          <div class="challenge-box" id="challenge-text" data-testid="challenge-text" aria-label="Characters to type">${esc(overlay.challenge)}</div>
          <div class="challenge-field-wrap">
            <label class="sr-only" for="challenge-input">Type the characters shown</label>
            <input id="challenge-input" class="manual-field challenge-input${ready ? ' is-ready' : ''}" data-input="challenge" data-testid="challenge-input" type="text" maxlength="32" placeholder="Type the 32 characters here…" value="${esc(overlay.entered)}" autocomplete="off" autocorrect="off" autocapitalize="off" spellcheck="false" aria-describedby="challenge-text challenge-count">
            <div class="manual-entry-note">
              <span>Manual entry only · paste disabled</span>
              <span class="count${ready ? ' is-ready' : ''}" data-testid="challenge-count">${overlay.entered.length} / 32</span>
            </div>
          </div>
          <p class="paste-warning" data-testid="paste-warning" role="alert" hidden>${icon('alert')}<span>Paste and drag-drop are disabled. Type the characters yourself.</span></p>
          <div class="exit-actions">
            <button class="btn btn-primary" type="button" data-action="return-to-study" data-testid="return-to-study-btn">Return to studying</button>
            <button class="btn btn-danger-ghost" type="button" data-action="end-early" data-testid="end-early-btn" ${ready ? '' : 'disabled'} title="${ready ? 'Ends this focus session now. Saved progress is kept.' : 'Type the characters above exactly to enable this button.'}">End session early</button>
            <div class="exit-divider"></div>
            <button class="btn btn-secondary" type="button" data-action="end-immediately" data-testid="end-immediately-btn" title="Ends the focus session now without typing the challenge. Saved progress is kept.">${icon('lock-open')}<span>End session immediately</span></button>
            <p class="exit-caption">Immediate emergency recovery: ⌃⇧⌘L while FocusLock is active.</p>
          </div>
        </div>
      </div>`;
  }

  function renderOverlay() {
    const overlay = state.overlay;
    if (!overlay || !state.session || state.view !== 'workspace') {
      if (els.overlayRoot) els.overlayRoot.innerHTML = '';
      if (els.viewRoot) {
        els.viewRoot.inert = false;
        els.viewRoot.removeAttribute('aria-hidden');
      }
      return;
    }
    els.viewRoot.inert = true;
    els.viewRoot.setAttribute('aria-hidden', 'true');
    els.overlayRoot.innerHTML = overlay.type === 'deep' ? deepOverlayHTML(overlay) : normalOverlayHTML(overlay);
    const timeEl = $('[data-overlay-time]', els.overlayRoot);
    if (timeEl) timeEl.textContent = formatClock(remainingSessionSeconds());
    updateOverlayState();
    const scroller = $('.exit-overlay', els.overlayRoot);
    if (scroller) scroller.scrollTop = 0;
    const focusTarget = overlay.type === 'deep' && overlay.unlocked ? $('#reflection-input') : $('#return-to-study-btn');
    if (focusTarget) {
      try { focusTarget.focus({ preventScroll: true }); } catch { /* ignore */ }
    }
  }

  function openExitOverlay() {
    if (!state.session || state.view !== 'workspace' || state.overlay) return;
    if (state.request) cancelActiveRequest({ restoreDraft: true, silent: true, render: true });
    state.ui.tutorError = '';
    state.showScratchpad = false;
    const scratchPanel = $('#scratchpad-panel');
    if (scratchPanel) scratchPanel.hidden = true;
    const scratchToggle = $('[data-testid="scratchpad-toggle"]');
    if (scratchToggle) scratchToggle.setAttribute('aria-expanded', 'false');
    state.overlay = state.session.deepFocus
      ? { type: 'deep', startedAt: now(), unlocked: false, reflection: '', passage: '' }
      : { type: 'normal', startedAt: now(), challenge: generateChallenge(), entered: '' };
    renderOverlay();
  }

  function closeExitOverlay() {
    if (!state.overlay) return;
    if (state.pasteWarningTimer) {
      clearTimeout(state.pasteWarningTimer);
      state.pasteWarningTimer = null;
    }
    state.overlay = null;
    els.overlayRoot.innerHTML = '';
    els.viewRoot.inert = false;
    els.viewRoot.removeAttribute('aria-hidden');
    state.showScratchpad = false;
    const scratchPanel = $('#scratchpad-panel');
    if (scratchPanel) scratchPanel.hidden = true;
    const scratchToggle = $('[data-testid="scratchpad-toggle"]');
    if (scratchToggle) scratchToggle.setAttribute('aria-expanded', 'false');
    if (state.view === 'workspace') {
      const exitBtn = $('[data-testid="exit-session-btn"]');
      if (exitBtn) {
        try { exitBtn.focus({ preventScroll: true }); } catch { /* ignore */ }
      }
    }
  }

  function flashPasteWarning(target) {
    const overlay = state.overlay;
    if (!overlay) return;
    const warning = $('[data-testid="paste-warning"]', els.overlayRoot);
    if (warning) warning.hidden = false;
    const field = manualInputKind(target) ? target : null;
    if (field) {
      field.classList.remove('is-shake');
      void field.offsetWidth;
      field.classList.add('is-shake');
      setTimeout(() => field.classList.remove('is-shake'), 260);
    }
    if (state.pasteWarningTimer) clearTimeout(state.pasteWarningTimer);
    state.pasteWarningTimer = setTimeout(() => {
      state.pasteWarningTimer = null;
      const current = $('[data-testid="paste-warning"]', els.overlayRoot);
      if (current) current.hidden = true;
    }, 2800);
  }

  function attemptEndEarly() {
    const overlay = state.overlay;
    if (!overlay || !state.session) return;
    if (overlay.type === 'deep') {
      if (!deepCanExit(overlay)) {
        toast('Complete the cool-down, reflection, and exact passage first.');
        return;
      }
      finishSession(false, 'deep-exit');
      return;
    }
    if (!normalCanExit(overlay)) {
      toast('Type the 32 characters exactly to end the session.');
      return;
    }
    finishSession(false, 'normal-exit');
  }

  /* ---------- Session finish + summary ---------- */

  function finishSession(completed, reason) {
    if (!state.session) return;
    const session = state.session;
    const overlay = state.overlay;
    if (state.request) cancelActiveRequest({ restoreDraft: false, silent: true, render: false });
    stopTick();
    if (state.pasteWarningTimer) {
      clearTimeout(state.pasteWarningTimer);
      state.pasteWarningTimer = null;
    }
    if (state.tutor) {
      const gradeMode = state.tutor.modes.grade;
      if (gradeMode && gradeMode.image) {
        releaseImageURL(gradeMode.image);
        gradeMode.image = null;
      }
    }

    const elapsedMs = Math.max(0, now() - session.startedAt);
    const focusedSeconds = clamp(Math.floor(elapsedMs / 1000), 0, session.plannedSeconds);
    const stats = { ...session.stats };
    const quizRecords = session.quizRecords.map((record) => ({ ...record, options: record.options.slice() }));
    const confidentConcepts = [];
    quizRecords.forEach((record) => {
      if (record.correct && record.confidence === 3 && !confidentConcepts.includes(record.concept)) {
        confidentConcepts.push(record.concept);
      }
    });
    const accuracy = stats.quizTotal > 0 ? Math.round((stats.quizCorrect / stats.quizTotal) * 100) : null;
    const reflection = overlay && overlay.type === 'deep' ? String(overlay.reflection || '').trim() : '';

    state.summary = {
      completed: Boolean(completed),
      reason: reason || (completed ? 'completed' : 'normal-exit'),
      plannedSeconds: session.plannedSeconds,
      plannedMinutes: Math.round(session.plannedSeconds / 60),
      focusedSeconds,
      deepFocus: Boolean(session.deepFocus),
      provider: session.provider,
      model: session.model,
      stats,
      accuracy,
      quizRecords,
      confidentConcepts,
      scratchpad: state.scratchpad || '',
      reflection,
      usage: { input: session.usage.input, output: session.usage.output },
      startedAtWall: session.startedAtWall,
      endedAtWall: Date.now()
    };

    if (document.activeElement && typeof document.activeElement.blur === 'function') document.activeElement.blur();
    state.session = null;
    state.tutor = null;
    state.request = null;
    state.overlay = null;
    state.scratchpad = '';
    state.showScratchpad = false;
    state.ui.notesPreviewId = null;
    state.ui.tutorError = '';
    state.setup.deepFocusEnabled = false;
    state.preferredStartMode = 'grade';
    els.overlayRoot.innerHTML = '';
    els.viewRoot.inert = false;
    els.viewRoot.removeAttribute('aria-hidden');
    state.view = 'summary';
    document.body.dataset.view = 'summary';
    renderSummary();
    window.scrollTo(0, 0);
  }

  function kvRow(label, value) {
    return `<div class="summary-kv"><span>${esc(label)}</span><span>${esc(String(value))}</span></div>`;
  }

  function summaryHTML(summary) {
    const completed = Boolean(summary.completed);
    const stats = summary.stats;
    const accuracyText = summary.accuracy === null ? '—' : `${summary.accuracy}%`;
    const reasonText = SUMMARY_REASONS[summary.reason] || (completed ? SUMMARY_REASONS.completed : 'Ended early');
    const confidentHTML = summary.confidentConcepts.length
      ? `<div class="confident-row" data-testid="confident-concepts">${summary.confidentConcepts.map((concept) => `<span class="confident-chip">${icon('check-circle')}<span>${esc(concept)}</span></span>`).join('')}</div>`
      : '<p data-testid="confident-empty">Mark a quiz answer correctly and rate yourself Confident to collect concepts here.</p>';
    const quizLine = stats.quizTotal > 0
      ? `You answered ${plural(stats.quizTotal, 'quiz question')} with ${summary.accuracy}% accuracy. Confidence is self-reported after correct answers.`
      : 'No quiz answers this session. Try Quiz Me next time to practice active recall.';
    const scratchHTML = summary.scratchpad.trim()
      ? `<div class="summary-scratch" data-testid="summary-scratchpad">${esc(summary.scratchpad)}</div>`
      : '<p data-testid="summary-scratchpad-empty">No quick-capture notes this session.</p>';
    const reflectionHTML = summary.reflection
      ? `<div class="summary-panel summary-panel--wide" data-testid="summary-reflection"><h3>Exit reflection</h3><p>${esc(summary.reflection)}</p></div>`
      : '';

    return `
      <div class="summary-view" data-testid="summary-view">
        <div class="summary-card">
          <span class="summary-icon${completed ? '' : ' is-saved'}">${icon(completed ? 'check-circle' : 'shield')}</span>
          <div class="summary-head">
            <h1 data-testid="summary-headline">${completed ? 'Session complete.' : 'Progress saved.'}</h1>
            <p>${completed ? 'Small sessions build lasting knowledge.' : 'Saved progress from a session that did not finish. It was not marked complete.'}</p>
            <span class="summary-reason" data-testid="summary-reason">${icon('info')}<span>${esc(reasonText)}</span></span>
          </div>

          <div class="summary-stats">
            <div class="summary-stat">
              <strong data-testid="summary-focused">${esc(formatClock(summary.focusedSeconds))}</strong>
              <span>Focused time</span>
            </div>
            <div class="summary-stat">
              <strong data-testid="summary-accuracy">${esc(accuracyText)}</strong>
              <span>Quiz accuracy</span>
            </div>
            <div class="summary-stat">
              <strong data-testid="summary-concepts">${summary.confidentConcepts.length}</strong>
              <span>Confident concepts</span>
            </div>
          </div>

          <div class="summary-details">
            <div class="summary-panel" data-testid="summary-session-panel">
              <h3>Session</h3>
              ${kvRow('Focused', formatClock(summary.focusedSeconds))}
              ${kvRow('Planned', `${summary.plannedMinutes} min`)}
              ${kvRow('Deep Focus', summary.deepFocus ? 'On' : 'Off')}
              ${kvRow('Outcome', completed ? 'Timer completed' : 'Ended early')}
            </div>
            <div class="summary-panel" data-testid="summary-model-panel">
              <h3>AI tutor</h3>
              ${kvRow('Provider', summary.provider)}
              ${kvRow('Model', summary.model)}
              ${kvRow('Tutor turns', stats.tutorTurns)}
              ${kvRow('Check Work checks', stats.workChecks)}
            </div>
            <div class="summary-panel summary-panel--wide" data-testid="summary-confident-panel">
              <h3>Confident concepts</h3>
              <p>${esc(quizLine)}</p>
              ${confidentHTML}
            </div>
            <div class="summary-panel summary-panel--wide" data-testid="summary-scratchpad-panel">
              <h3>Quick capture</h3>
              ${scratchHTML}
            </div>
            ${reflectionHTML}
          </div>

          <div class="summary-actions">
            <button class="btn btn-primary" type="button" data-action="summary-done" data-testid="summary-done-btn">${icon('arrow-right')}<span>Done</span></button>
            <button class="btn btn-secondary" type="button" data-action="export-markdown" data-testid="export-markdown-btn">${icon('download')}<span>Export Markdown</span></button>
            <button class="btn btn-secondary" type="button" data-action="export-anki" data-testid="export-anki-btn" ${summary.quizRecords.length ? '' : 'disabled'} title="${summary.quizRecords.length ? 'Download a two-column CSV for Anki' : 'Answer at least one quiz question to enable Anki export.'}">${icon('stack')}<span>Anki CSV</span></button>
          </div>
          <p class="summary-footnote">Exports are generated locally in this browser — nothing is uploaded. Anki CSV contains the quiz questions you answered this session.</p>
        </div>
      </div>`;
  }

  function renderSummary() {
    const summary = state.summary;
    if (!summary) return;
    state.view = 'summary';
    document.body.dataset.view = 'summary';
    els.viewRoot.inert = false;
    els.viewRoot.removeAttribute('aria-hidden');
    els.viewRoot.innerHTML = summaryHTML(summary);
  }

  function summaryMarkdown(summary) {
    const lines = [];
    lines.push('# FocusLock Study Session');
    lines.push('');
    lines.push(`Date: ${new Date(summary.startedAtWall).toLocaleString('en-US', { dateStyle: 'medium', timeStyle: 'short' })}`);
    lines.push(`Focused: ${Math.floor(summary.focusedSeconds / 60)} minutes`);
    lines.push(`Completed: ${summary.completed ? 'Yes' : 'No'}`);
    lines.push(`Quiz accuracy: ${summary.stats.quizCorrect}/${summary.stats.quizTotal}`);
    lines.push(`Deep Focus: ${summary.deepFocus ? 'On' : 'Off'}`);
    lines.push(`Provider: ${summary.provider} · Model: ${summary.model}`);
    lines.push(`Tutor turns: ${summary.stats.tutorTurns} · Check Work checks: ${summary.stats.workChecks}`);
    lines.push(`Outcome: ${SUMMARY_REASONS[summary.reason] || (summary.completed ? SUMMARY_REASONS.completed : 'Ended early')}`);
    lines.push('');
    lines.push('## Scratchpad');
    lines.push('');
    lines.push(summary.scratchpad.trim() ? summary.scratchpad : '(empty)');
    if (summary.confidentConcepts.length) {
      lines.push('');
      lines.push('## Confident concepts');
      lines.push('');
      summary.confidentConcepts.forEach((concept) => lines.push(`- ${concept}`));
    }
    if (summary.reflection) {
      lines.push('');
      lines.push('## Exit reflection');
      lines.push('');
      lines.push(summary.reflection);
    }
    if (summary.quizRecords.length) {
      lines.push('');
      lines.push('## Quiz questions');
      summary.quizRecords.forEach((record, index) => {
        lines.push('');
        lines.push(`### ${index + 1}. ${record.concept}`);
        lines.push('');
        lines.push(`**Question:** ${record.question}`);
        lines.push('');
        lines.push(`**Answer:** ${record.options[record.correctIndex]}`);
        lines.push('');
        lines.push(`**Your answer:** ${record.options[record.selectedIndex]} — ${record.correct ? 'Correct' : 'Incorrect'}`);
        lines.push('');
        lines.push(`**Confidence:** ${CONFIDENCE_LABELS[record.confidence] || 'Not rated'}`);
        lines.push('');
        lines.push(record.explanation);
      });
    }
    return `${lines.join('\n')}\n`;
  }

  function csvField(value) {
    return `"${String(value ?? '').replace(/"/g, '""')}"`;
  }

  function summaryAnkiCSV(summary) {
    return summary.quizRecords.map((record) => {
      const back = `${record.options[record.correctIndex]}\n\n${record.explanation}`;
      return `${csvField(record.question)},${csvField(back)}`;
    }).join('\r\n');
  }

  function downloadText(filename, mime, text) {
    const blob = new Blob([text], { type: mime });
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.download = filename;
    link.rel = 'noopener';
    link.style.display = 'none';
    document.body.appendChild(link);
    link.click();
    link.remove();
    setTimeout(() => {
      try { URL.revokeObjectURL(url); } catch { /* ignore */ }
    }, 1200);
  }

  function exportSummaryMarkdown() {
    const summary = state.summary;
    if (!summary) return;
    downloadText('FocusLock-Session.md', 'text/markdown;charset=utf-8', summaryMarkdown(summary));
    toast('Exported FocusLock-Session.md.');
  }

  function exportSummaryAnki() {
    const summary = state.summary;
    if (!summary || !summary.quizRecords.length) return;
    downloadText('FocusLock-Flashcards.csv', 'text/csv;charset=utf-8', summaryAnkiCSV(summary));
    toast('Exported FocusLock-Flashcards.csv.');
  }

  function summaryDone() {
    if (state.view !== 'summary') return;
    state.summary = null;
    state.virtualOffset = 0;
    state.setup.deepFocusEnabled = false;
    state.setup.showNoteEditor = false;
    state.setup.noteDraft = '';
    state.setup.importFeedback = null;
    state.setup.librarySearch = '';
    state.setup.canvasError = '';
    state.setup.canvasForm = { url: '', token: '' };
    state.preferredStartMode = 'grade';
    state.scratchpad = '';
    state.showScratchpad = false;
    state.ui = { notesPreviewId: null, mobilePane: 'tutor', modelError: '', tutorError: '' };
    state.tour = null;
    removeTourParam();
    renderSetup();
    window.scrollTo(0, 0);
    toast('Ready when you are. Your library and preferences are kept.');
  }

  /* ---------- Demo reset + setup tour ---------- */

  function removeTourParam() {
    try {
      const url = new URL(window.location.href);
      if (!url.searchParams.has('tour')) return;
      url.searchParams.delete('tour');
      window.history.replaceState(null, '', `${url.pathname}${url.search}${url.hash}`);
    } catch { /* History may be unavailable for local files; the tour still works once. */ }
  }

  function clearTourQuery() {
    state.tour = null;
    removeTourParam();
  }

  function resetDemo() {
    if (state.request) cancelActiveRequest({ restoreDraft: false, silent: true, render: false });
    stopTick();
    if (state.pasteWarningTimer) {
      clearTimeout(state.pasteWarningTimer);
      state.pasteWarningTimer = null;
    }
    if (state.tutor) {
      const gradeMode = state.tutor.modes.grade;
      if (gradeMode && gradeMode.image) releaseImageURL(gradeMode.image);
    }
    state.session = null;
    state.tutor = null;
    state.request = null;
    state.overlay = null;
    state.summary = null;
    state.scratchpad = '';
    state.showScratchpad = false;
    state.virtualOffset = 0;
    state.preferredStartMode = 'grade';
    state.ui = { notesPreviewId: null, mobilePane: 'tutor', modelError: '', tutorError: '' };
    state.setup = freshSetup();
    state.library = { docs: SAMPLE_DOCS.map(cloneDoc), pastedNotes: '' };
    try {
      localStorage.removeItem(STORAGE_DOCS_KEY);
      localStorage.removeItem(STORAGE_NOTES_KEY);
    } catch { /* ignore */ }
    clearTourQuery();
    if (els.overlayRoot) els.overlayRoot.innerHTML = '';
    if (els.toastRoot) els.toastRoot.innerHTML = '';
    if (els.viewRoot) {
      els.viewRoot.inert = false;
      els.viewRoot.removeAttribute('aria-hidden');
    }
    if (document.activeElement && typeof document.activeElement.blur === 'function') document.activeElement.blur();
    renderSetup();
    window.scrollTo(0, 0);
    toast('Demo reset. Sample library restored.');
  }

  function scrollToTourTarget(target, { smooth = false } = {}) {
    const selector = {
      canvas: '#canvas-card',
      library: '#library-search-panel',
      tutor: '#start-section',
      deepfocus: '#deep-focus-card',
      start: '#start-section'
    }[target];
    if (!selector) return;
    const effectiveTarget = target === 'tutor' || target === 'start' ? '#start-section' : target;
    const targetEl = effectiveTarget === 'start' ? $('#start-section') : $(selector);
    if (!targetEl) return;
    const reduce = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    targetEl.scrollIntoView({ behavior: smooth && !reduce ? 'smooth' : 'auto', block: 'center' });
    targetEl.classList.remove('tour-flash-card');
    void targetEl.offsetWidth;
    targetEl.classList.add('tour-flash-card');
    setTimeout(() => targetEl.classList.remove('tour-flash-card'), 2300);
    if (target === 'library') {
      const search = $('#library-search');
      if (search) {
        try { search.focus({ preventScroll: true }); } catch { /* ignore */ }
      }
    }
  }

  function handleTourJump(target) {
    if (!TOUR_TARGETS.includes(target)) return;
    state.tour = target;
    $$('.tour-link').forEach((link) => link.classList.toggle('is-active', link.dataset.target === target));
    scrollToTourTarget(target, { smooth: true });
  }

  /* ---------- Setup interactions ---------- */

  function updateDurationUI() {
    const minutes = state.setup.durationMinutes;
    $$('.duration-btn').forEach((btn) => {
      btn.setAttribute('aria-pressed', String(Number(btn.dataset.minutes) === minutes));
    });
    const custom = $('#duration-custom');
    if (custom && document.activeElement !== custom) custom.value = String(minutes);
    const aside = $('#duration-section .section-aside');
    if (aside) aside.textContent = `${minutes} min planned`;
  }

  function setDurationMinutes(value) {
    const minutes = Math.round(Number(value));
    if (!Number.isFinite(minutes)) return;
    state.setup.durationMinutes = clamp(minutes, 1, 240);
    updateDurationUI();
  }

  function clearCanvasError() {
    if (!state.setup.canvasError) return;
    state.setup.canvasError = '';
    const error = $('[data-testid="canvas-error"]');
    if (error) error.remove();
  }

  function handleCanvasConnect() {
    const s = state.setup;
    const url = s.canvasForm.url.trim();
    const token = s.canvasForm.token.trim();
    if (!url) {
      s.canvasError = 'Enter your Canvas address, such as yourschool.instructure.com.';
    } else if (!isValidCanvasHost(url)) {
      s.canvasError = 'Enter a valid HTTPS Canvas address (http://localhost is allowed for testing).';
    } else if (!token) {
      s.canvasError = 'Enter an API token. This demo never sends or stores it.';
    } else {
      s.canvasConnected = true;
      s.canvasSyncedAt = Date.now();
      s.canvasForm = { url: '', token: '' };
      s.canvasError = '';
      rerenderSetupKeepScroll();
      toast('Sample Canvas connected. Nothing was sent or stored.');
      return;
    }
    s.canvasForm.url = url;
    s.canvasForm.token = token;
    rerenderSetupKeepScroll();
    if (!url || !isValidCanvasHost(url)) {
      const field = $('#canvas-url');
      if (field) field.focus({ preventScroll: true });
    } else {
      const field = $('#canvas-token');
      if (field) field.focus({ preventScroll: true });
    }
  }

  async function copyMessage(mode, index) {
    const ms = state.tutor && state.tutor.modes[mode];
    const message = ms && ms.messages[Number(index)];
    if (!message || message.role !== 'assistant') return;
    const text = message.text;
    try {
      if (navigator.clipboard && typeof navigator.clipboard.writeText === 'function') {
        await navigator.clipboard.writeText(text);
        toast('Feedback copied as Markdown.');
        return;
      }
    } catch { /* fall through to the selection fallback */ }
    try {
      const area = document.createElement('textarea');
      area.value = text;
      area.setAttribute('readonly', '');
      area.style.position = 'fixed';
      area.style.opacity = '0';
      document.body.appendChild(area);
      area.select();
      let ok = false;
      try { ok = document.execCommand('copy'); } catch { ok = false; }
      area.remove();
      toast(ok ? 'Feedback copied as Markdown.' : 'Copy failed in this browser.');
    } catch {
      toast('Copy failed in this browser.');
    }
  }

  /* ---------- Delegated view handlers ---------- */

  function handleViewClick(event) {
    const target = event.target && event.target.closest ? event.target : null;
    if (!target) return;
    const trigger = target.closest('[data-action]');
    if (!trigger || !els.viewRoot.contains(trigger)) return;
    const action = trigger.dataset.action;

    switch (action) {
      case 'canvas-sync': {
        if (!state.setup.canvasConnected) return;
        trigger.classList.add('is-spinning');
        setTimeout(() => trigger.classList.remove('is-spinning'), 550);
        state.setup.canvasSyncedAt = Date.now();
        const subtitle = $('#canvas-sync-subtitle');
        if (subtitle) subtitle.textContent = syncSubtitle();
        toast('Sample Canvas synced just now.');
        return;
      }
      case 'canvas-disconnect': {
        state.setup.canvasConnected = false;
        state.setup.canvasError = '';
        rerenderSetupKeepScroll();
        toast('Sample Canvas disconnected. Nothing was deleted.');
        return;
      }
      case 'pick-files': {
        const input = $('#library-file-input');
        if (input) input.click();
        return;
      }
      case 'add-sample-file': addExtraSampleDoc(); return;
      case 'toggle-note-editor':
        if (state.setup.showNoteEditor) closeNoteEditor();
        else openNoteEditor();
        return;
      case 'save-note': saveNoteFromEditor(); return;
      case 'edit-note': openNoteEditor(); return;
      case 'remove-note': removePersonalNote(); return;
      case 'cancel-note-editor': closeNoteEditor(); return;
      case 'remove-doc': removeDocById(trigger.dataset.id || ''); return;
      case 'restore-samples': restoreSampleLibrary(); return;
      case 'duration-preset': setDurationMinutes(Number(trigger.dataset.minutes)); return;
      case 'duration-step': setDurationMinutes(state.setup.durationMinutes + Number(trigger.dataset.step || 0)); return;
      case 'start-session': startSession(state.preferredStartMode); return;
      case 'tour-jump': handleTourJump(trigger.dataset.target || ''); return;
      case 'summary-done': summaryDone(); return;
      case 'export-markdown': exportSummaryMarkdown(); return;
      case 'export-anki': exportSummaryAnki(); return;
      default: break;
    }

    if (state.view !== 'workspace' || !state.session || !state.tutor) return;

    switch (action) {
      case 'switch-mode': switchMode(trigger.dataset.mode); return;
      case 'suggestion': {
        if (state.request || state.tutor.activeMode !== 'explain') return;
        state.tutor.modes.explain.draft = trigger.dataset.text || '';
        submitTutorPrompt();
        return;
      }
      case 'copy-message': {
        copyMessage(trigger.dataset.mode || '', trigger.dataset.index || '0');
        return;
      }
      case 'use-sample-worksheet': useSampleWorksheet(); return;
      case 'pick-work-image': {
        const input = $('#work-image-input');
        if (input) input.click();
        return;
      }
      case 'remove-work-image': setGradeImage(null); return;
      case 'stop-request': cancelActiveRequest(); return;
      case 'quiz-start': startQuizQuestion(); return;
      case 'quiz-next': startQuizQuestion(); return;
      case 'quiz-option': answerQuiz(Number(trigger.dataset.index)); return;
      case 'quiz-confidence': setQuizConfidence(Number(trigger.dataset.value)); return;
      case 'toggle-doc-preview': toggleNotesPreview(trigger.dataset.id || ''); return;
      case 'toggle-scratchpad': toggleScratchpad(); return;
      case 'close-scratchpad': closeScratchpad(); return;
      case 'request-exit': openExitOverlay(); return;
      case 'mobile-pane': setMobilePane(trigger.dataset.pane || ''); return;
      default: break;
    }
  }

  function handleViewInput(event) {
    const target = event.target;
    const kind = target && target.dataset ? target.dataset.input : '';
    if (!kind) return;
    const s = state.setup;
    switch (kind) {
      case 'canvas-url':
        s.canvasForm.url = target.value;
        clearCanvasError();
        break;
      case 'canvas-token':
        s.canvasForm.token = target.value;
        clearCanvasError();
        break;
      case 'note-draft':
        s.noteDraft = target.value;
        break;
      case 'library-search': {
        s.librarySearch = target.value;
        const results = $('#library-search-results');
        if (results) results.innerHTML = renderSearchResultsHTML();
        break;
      }
      case 'model':
        s.model = target.value;
        if (state.ui.modelError) {
          state.ui.modelError = '';
          const error = $('#model-error');
          if (error) error.remove();
        }
        break;
      case 'tutor-draft':
        setTutorDraft(target.value);
        clearTutorError();
        break;
      case 'scratchpad':
        state.scratchpad = target.value;
        break;
      default: break;
    }
  }

  function handleViewChange(event) {
    const target = event.target;
    const kind = target && target.dataset ? target.dataset.change : '';
    if (!kind) return;
    switch (kind) {
      case 'library-files': {
        const files = target.files;
        if (files && files.length) processLibraryFiles(files);
        target.value = '';
        break;
      }
      case 'work-image': {
        const files = target.files;
        if (files && files.length) handleWorkImageFiles(files);
        target.value = '';
        break;
      }
      case 'provider': {
        const provider = target.value;
        if (!PROVIDERS[provider]) return;
        state.setup.provider = provider;
        state.setup.model = PROVIDERS[provider].model;
        state.ui.modelError = '';
        rerenderSetupKeepScroll();
        const select = $('#provider-select');
        if (select) {
          try { select.focus({ preventScroll: true }); } catch { /* ignore */ }
        }
        break;
      }
      case 'duration-custom': {
        const raw = String(target.value || '').trim();
        const minutes = Number(raw);
        if (raw && Number.isInteger(minutes) && minutes >= 1 && minutes <= 240) {
          state.setup.durationMinutes = minutes;
          updateDurationUI();
        } else {
          target.value = String(state.setup.durationMinutes);
          toast('Choose a session length between 1 and 240 minutes.');
          updateDurationUI();
        }
        break;
      }
      case 'deep-focus':
        state.setup.deepFocusEnabled = Boolean(target.checked);
        syncDeepFocusSetupUI();
        break;
      default: break;
    }
  }

  function handleViewSubmit(event) {
    const form = event.target;
    const kind = form && form.dataset ? form.dataset.form : '';
    if (kind === 'canvas-connect') {
      event.preventDefault();
      handleCanvasConnect();
    } else if (kind === 'composer') {
      event.preventDefault();
      submitTutorPrompt();
    }
  }

  function handleViewDragOver(event) {
    const zone = event.target && event.target.closest ? event.target.closest('#library-dropzone') : null;
    if (!zone) return;
    if (event.dataTransfer && Array.from(event.dataTransfer.types || []).includes('Files')) {
      event.preventDefault();
      event.dataTransfer.dropEffect = 'copy';
      zone.classList.add('is-dragging');
    }
  }

  function handleViewDragLeave(event) {
    const zone = event.target && event.target.closest ? event.target.closest('#library-dropzone') : null;
    if (!zone) return;
    if (!event.relatedTarget || !zone.contains(event.relatedTarget)) zone.classList.remove('is-dragging');
  }

  function handleViewDrop(event) {
    const zone = event.target && event.target.closest ? event.target.closest('#library-dropzone') : null;
    if (!zone) return;
    event.preventDefault();
    zone.classList.remove('is-dragging');
    const files = event.dataTransfer ? event.dataTransfer.files : null;
    if (files && files.length) processLibraryFiles(files);
  }

  /* ---------- Overlay handlers ---------- */

  function handleOverlayClick(event) {
    const target = event.target && event.target.closest ? event.target : null;
    if (!target) return;
    const trigger = target.closest('[data-action]');
    if (!trigger || !els.overlayRoot.contains(trigger)) return;
    const action = trigger.dataset.action;
    if (action === 'return-to-study') closeExitOverlay();
    else if (action === 'end-early') attemptEndEarly();
    else if (action === 'end-immediately') finishSession(false, 'immediate');
  }

  function handleOverlayInput(event) {
    const target = event.target;
    const overlay = state.overlay;
    if (!overlay || !target || !target.dataset) return;
    const kind = target.dataset.input;
    if (!kind) return;
    if (event.isComposing) return;
    if (overlay.type === 'deep') {
      if (!overlay.unlocked) return;
      if (kind === 'reflection') {
        let value = String(target.value || '');
        if (value.length > LIMITS.maxReflectionChars) {
          value = value.slice(0, LIMITS.maxReflectionChars);
          target.value = value;
        }
        overlay.reflection = value;
        updateOverlayState();
      } else if (kind === 'passage') {
        const clean = sanitizePassageInput(target.value);
        if (clean !== target.value) {
          target.value = clean;
          try { target.setSelectionRange(clean.length, clean.length); } catch { /* ignore */ }
        }
        overlay.passage = clean;
        updateOverlayState();
      }
      return;
    }
    if (kind === 'challenge') {
      let value = String(target.value || '').slice(0, 32);
      if (value !== target.value) target.value = value;
      overlay.entered = value;
      updateOverlayState();
    }
  }

  function trapOverlayFocus(event) {
    const dialog = $('[data-testid="exit-dialog"]', els.overlayRoot);
    if (!dialog) return;
    const focusable = $$('button:not([disabled]), [href], input:not([disabled]), textarea:not([disabled]), select:not([disabled]), [tabindex]:not([tabindex="-1"])', dialog)
      .filter((el) => !el.hidden && el.offsetParent !== null);
    if (!focusable.length) {
      event.preventDefault();
      return;
    }
    const first = focusable[0];
    const last = focusable[focusable.length - 1];
    const active = document.activeElement;
    if (event.shiftKey) {
      if (active === first || !dialog.contains(active)) {
        event.preventDefault();
        last.focus();
      }
    } else if (active === last || !dialog.contains(active)) {
      event.preventDefault();
      first.focus();
    }
  }

  /* ---------- Keyboard shortcuts ---------- */

  function handleSelectionExplain() {
    if (!state.tutor || !state.session || state.view !== 'workspace' || state.overlay) return false;
    if (state.tutor.activeMode === 'feynman') {
      toast('Selection explain is off in Feynman mode so your notes stay hidden.');
      return false;
    }
    if (state.request) {
      toast('Finish or stop the current response first.');
      return false;
    }
    const selection = window.getSelection ? window.getSelection() : null;
    if (!selection || selection.isCollapsed) {
      toast('Select a passage in the reference notes first.');
      return false;
    }
    const raw = String(selection.toString() || '').replace(/\s+/g, ' ').trim();
    if (!raw) {
      toast('Select a passage in the reference notes first.');
      return false;
    }
    const anchor = selection.anchorNode;
    const anchorEl = anchor && (anchor.nodeType === 1 ? anchor : anchor.parentElement);
    if (!anchorEl || !anchorEl.closest || !anchorEl.closest('#notes-content')) {
      toast('Select a passage in the reference notes first.');
      return false;
    }
    const clipped = raw.length > 1800 ? `${raw.slice(0, 1800).trim()}…` : raw;
    state.tutor.modes.explain.draft = `Explain this passage from my notes: “${clipped}”`;
    const ok = switchMode('explain', { silent: true });
    if (!ok) return false;
    try { selection.removeAllRanges(); } catch { /* ignore */ }
    submitTutorPrompt();
    return true;
  }

  function handleGlobalKeydown(event) {
    const key = event.key || '';
    const lower = key.toLowerCase();
    const mod = event.metaKey || event.ctrlKey;

    // Emergency recovery: ⌃⇧⌘L ends any active focus session immediately.
    if (event.ctrlKey && event.shiftKey && event.metaKey && !event.altKey && (event.code === 'KeyL' || lower === 'l')) {
      if (state.session && state.view === 'workspace') {
        event.preventDefault();
        event.stopPropagation();
        finishSession(false, 'emergency');
      }
      return;
    }

    if (state.overlay) {
      const target = event.target && event.target.dataset ? event.target : null;
      const inputKind = manualInputKind(target);
      if (mod && lower === 'v' && inputKind) {
        event.preventDefault();
        event.stopPropagation();
        flashPasteWarning(target);
        return;
      }
      if (key === 'Escape') {
        event.preventDefault();
        event.stopPropagation();
        closeExitOverlay();
        return;
      }
      if (key === 'Tab') {
        trapOverlayFocus(event);
        return;
      }
      if (mod && (['1', '2', '3', '4'].includes(key) || ['j', 'e'].includes(lower) || key === 'Enter')) {
        event.preventDefault();
      }
      return;
    }

    if (state.view === 'setup') {
      if (mod && key === 'Enter') {
        const startBtn = $('#start-session-btn');
        if (startBtn && !startBtn.disabled) {
          event.preventDefault();
          startSession(state.preferredStartMode);
        }
      }
      return;
    }

    if (state.view !== 'workspace' || !state.session || !state.tutor) return;

    if (key === 'Escape' && state.showScratchpad) {
      event.preventDefault();
      closeScratchpad();
      return;
    }

    if (mod && !event.altKey) {
      if (['1', '2', '3', '4'].includes(key)) {
        event.preventDefault();
        switchMode(MODE_ORDER[Number(key) - 1]);
        return;
      }
      if (lower === 'j') {
        event.preventDefault();
        toggleScratchpad();
        return;
      }
      if (lower === 'e') {
        event.preventDefault();
        handleSelectionExplain();
        return;
      }
      if (key === 'Enter' && state.tutor.activeMode !== 'quiz') {
        event.preventDefault();
        submitTutorPrompt();
      }
    }
  }

  /* ---------- Wiring + init ---------- */

  function bindEvents() {
    els.viewRoot.addEventListener('click', handleViewClick);
    els.viewRoot.addEventListener('input', handleViewInput);
    els.viewRoot.addEventListener('change', handleViewChange);
    els.viewRoot.addEventListener('submit', handleViewSubmit);
    els.viewRoot.addEventListener('dragover', handleViewDragOver);
    els.viewRoot.addEventListener('dragleave', handleViewDragLeave);
    els.viewRoot.addEventListener('drop', handleViewDrop);

    els.overlayRoot.addEventListener('click', handleOverlayClick);
    els.overlayRoot.addEventListener('input', handleOverlayInput);
    els.overlayRoot.addEventListener('compositionend', (event) => handleOverlayInput({ target: event.target }));
    els.overlayRoot.addEventListener('dragover', (event) => {
      if (state.overlay) event.preventDefault();
    });
    els.overlayRoot.addEventListener('drop', (event) => {
      if (!state.overlay) return;
      event.preventDefault();
      event.stopPropagation();
      flashPasteWarning(event.target);
    });
    els.overlayRoot.addEventListener('paste', (event) => {
      if (!state.overlay || !manualInputKind(event.target)) return;
      event.preventDefault();
      event.stopPropagation();
      flashPasteWarning(event.target);
    });
    els.overlayRoot.addEventListener('contextmenu', (event) => {
      if (!state.overlay) return;
      const target = event.target && event.target.closest ? event.target : null;
      if (!target) return;
      if (manualInputKind(target) || target.closest('.passage-display, .challenge-box')) {
        event.preventDefault();
      }
    });
    els.overlayRoot.addEventListener('beforeinput', (event) => {
      if (!state.overlay || !manualInputKind(event.target)) return;
      const type = event.inputType || '';
      if (/^insertFrom(Paste|Drop|Yank)/i.test(type) || (type === 'insertReplacementText' && !event.isComposing)) {
        event.preventDefault();
        flashPasteWarning(event.target);
      }
    });

    window.addEventListener('keydown', handleGlobalKeydown, true);
    window.addEventListener('dragover', (event) => {
      if (event.dataTransfer && Array.from(event.dataTransfer.types || []).includes('Files')) event.preventDefault();
    });
    window.addEventListener('drop', (event) => {
      if (event.dataTransfer && Array.from(event.dataTransfer.types || []).includes('Files')) event.preventDefault();
    });

    const resetBtn = $('[data-testid="reset-demo-btn"]');
    if (resetBtn) resetBtn.addEventListener('click', resetDemo);
  }

  function getDemoState() {
    const overlay = state.overlay;
    const session = state.session;
    const overlayState = overlay ? {
      type: overlay.type,
      unlocked: overlay.type === 'deep' ? Boolean(overlay.unlocked) : true,
      cooldownRemaining: overlay.type === 'deep' ? cooldownRemaining(overlay) : 0,
      cooldownRemainingMs: overlay.type === 'deep'
        ? Math.max(0, LIMITS.cooldownSeconds * 1000 - (now() - overlay.startedAt))
        : 0,
      reflectionWords: overlay.type === 'deep' ? reflectionWordCount(overlay.reflection) : 0,
      reflectionReady: overlay.type === 'deep' ? deepReflectionReady(overlay) : false,
      passageReady: overlay.type === 'deep' ? deepPassageReady(overlay) : false,
      canExit: overlay.type === 'deep' ? deepCanExit(overlay) : normalCanExit(overlay),
      challengeLength: overlay.type === 'normal' ? overlay.challenge.length : 0,
      enteredLength: overlay.type === 'normal' ? overlay.entered.length : 0
    } : null;
    const sessionState = session ? {
      remaining: remainingSessionSeconds(),
      remainingMs: Math.max(0, session.plannedSeconds * 1000 - Math.max(0, now() - session.startedAt)),
      plannedSeconds: session.plannedSeconds,
      deepFocus: session.deepFocus,
      stats: { ...session.stats },
      quizRecordCount: session.quizRecords.length,
      usage: { ...session.usage }
    } : null;
    const summaryState = state.summary ? {
      completed: state.summary.completed,
      reason: state.summary.reason,
      focusedSeconds: state.summary.focusedSeconds,
      focused: formatClock(state.summary.focusedSeconds),
      accuracy: state.summary.accuracy,
      accuracyText: state.summary.accuracy === null ? '—' : `${state.summary.accuracy}%`,
      confidentConcepts: state.summary.confidentConcepts.slice(),
      quizRecords: state.summary.quizRecords.map((record) => ({
        questionId: record.questionId,
        concept: record.concept,
        correct: record.correct,
        confidence: record.confidence
      })),
      scratchpad: state.summary.scratchpad,
      stats: { ...state.summary.stats }
    } : null;
    const tutorState = state.tutor ? {
      activeMode: state.tutor.activeMode,
      counts: MODE_ORDER.reduce((acc, id) => {
        acc[id] = state.tutor.modes[id].messages.length;
        return acc;
      }, {}),
      quiz: state.tutor.modes.quiz.question ? {
        id: state.tutor.modes.quiz.question.id,
        concept: state.tutor.modes.quiz.question.concept,
        answered: state.tutor.modes.quiz.selected !== null,
        confidence: state.tutor.modes.quiz.confidence
      } : null
    } : null;

    return {
      view: state.view,
      tour: state.tour,
      overlay: overlayState,
      session: sessionState,
      summary: summaryState,
      tutor: tutorState,
      request: state.request ? { kind: state.request.kind, mode: state.request.mode, phase: state.request.phase } : null,
      library: {
        docs: state.library.docs.map((doc) => ({ id: doc.id, title: doc.title, isSample: Boolean(doc.isSample) })),
        noteLength: state.library.pastedNotes.length
      },
      setup: {
        canvasConnected: Boolean(state.setup.canvasConnected),
        durationMinutes: state.setup.durationMinutes,
        provider: state.setup.provider,
        model: state.setup.model,
        deepFocusEnabled: Boolean(state.setup.deepFocusEnabled)
      }
    };
  }

  function init() {
    els.viewRoot = $('#view-root');
    els.overlayRoot = $('#overlay-root');
    els.toastRoot = $('#toast-root');
    if (!els.viewRoot || !els.overlayRoot) return;

    let requestedTour = '';
    try {
      const params = new URLSearchParams(window.location.search);
      const value = (params.get('tour') || '').toLowerCase();
      if (TOUR_TARGETS.includes(value)) requestedTour = value;
    } catch { requestedTour = ''; }

    if (requestedTour) {
      state.tour = requestedTour;
      if (requestedTour === 'deepfocus') state.setup.deepFocusEnabled = true;
      if (requestedTour === 'tutor') state.preferredStartMode = 'explain';
      removeTourParam();
    }

    state.library = loadLibrary();
    bindEvents();
    renderSetup();

    if (requestedTour === 'tutor') {
      const canStart = hasMaterials();
      if (canStart) startSession('explain');
      state.preferredStartMode = 'grade';
      if (!canStart) state.tour = null;
    } else if (requestedTour) {
      requestAnimationFrame(() => {
        requestAnimationFrame(() => scrollToTourTarget(requestedTour, { smooth: false }));
      });
    }
  }

  window.FocusLockDemo = {
    advanceTime(ms) {
      const delta = Number(ms);
      if (!Number.isFinite(delta) || delta < 0) return getDemoState();
      state.virtualOffset += delta;
      tick();
      return getDemoState();
    },
    getState: getDemoState
  };

  init();
})();
