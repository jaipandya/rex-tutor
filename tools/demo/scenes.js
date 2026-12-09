// The README demos, as a list of states. Each state is drawn by stage.html and held for `ms`.
// Tutor screens come from tools/demo/build/<chapter>.json (the real renderer); `tutor` picks one
// by its tag. Panes, prompts and the user are made up: nothing here comes from a real machine.
(function () {
  const PROMPT = "you@mac ~ % ";

  // Layout trees: { pane } or { dir: "h" | "v", a, b } (h: a left of b; v: a above b).
  const ONE = { pane: "A" };
  const TWO = { dir: "h", a: { pane: "A" }, b: { pane: "B" } };
  const THREE = { dir: "h", a: { pane: "A" }, b: { dir: "v", a: { pane: "B" }, b: { pane: "C" } } };

  const prompt = (typed, ran) => (ran ? [PROMPT + typed] : []).concat(ran ? [PROMPT] : [PROMPT + (typed || "")]);
  const typing = (base, text, step) => {
    // One state per few characters, so the command appears as it's typed.
    const out = [];
    for (let i = step; i < text.length + step; i += step) {
      out.push(Object.assign({}, base, { ms: 70, panes: Object.assign({}, base.panes, { [base.focus]: prompt(text.slice(0, i)) }) }));
    }
    return out;
  };

  const learn = [];
  const s0 = { layout: ONE, focus: "A", tutorFocus: true, panes: { A: prompt("") }, tutor: "intro" };
  learn.push(Object.assign({}, s0, { ms: 2600 }));
  learn.push(Object.assign({}, s0, { ms: 700, key: ["⏎"], keyText: "start" }));
  const s1 = { layout: ONE, focus: "A", panes: { A: prompt("") }, tutor: "step:split_right" };
  learn.push(Object.assign({}, s1, { ms: 2200 }));
  learn.push(Object.assign({}, s1, { ms: 700, key: ["⌘", "D"], keyText: "split right" }));
  const s2 = { layout: TWO, focus: "B", panes: { A: prompt(""), B: prompt("") }, tutor: "done+split_down" };
  learn.push(Object.assign({}, s2, { ms: 3800, key: ["⌘", "D"], keyText: "split right" }));
  learn.push(Object.assign({}, s2, { ms: 600 }));
  learn.push(...typing(s2, "rex split --split=below", 2));
  learn.push(Object.assign({}, s2, { ms: 500, panes: { A: prompt(""), B: prompt("rex split --split=below") }, key: ["⏎"], keyText: "run" }));
  const s3 = { layout: THREE, focus: "C", panes: { A: prompt(""), B: prompt("rex split --split=below", true), C: prompt("") }, tutor: "done+focus" };
  learn.push(Object.assign({}, s3, { ms: 3800 }));
  learn.push(Object.assign({}, s3, { ms: 700, key: ["⌥", "⌘", "←"], keyText: "focus left" }));
  const s4 = Object.assign({}, s3, { focus: "A", tutor: "done+zoom" });
  learn.push(Object.assign({}, s4, { ms: 3600, key: ["⌥", "⌘", "←"], keyText: "focus left" }));
  learn.push(Object.assign({}, s4, { ms: 700, key: ["⇧", "⌘", "↩"], keyText: "zoom" }));
  const s5 = Object.assign({}, s4, { zoomed: "A", tutor: "done+unzoom" });
  learn.push(Object.assign({}, s5, { ms: 4200, key: ["⇧", "⌘", "↩"], keyText: "zoom" }));

  const q = { layout: THREE, focus: "A", tutorFocus: true, panes: { A: prompt(""), B: prompt(""), C: prompt("") } };
  const quiz = [
    Object.assign({}, q, { ms: 2600, tutor: "quiz_intro" }),
    Object.assign({}, q, { ms: 600, tutor: "quiz_intro", key: ["⏎"], keyText: "begin" }),
    Object.assign({}, q, { ms: 2000, tutor: "quiz:typed" }),
    Object.assign({}, q, { ms: 600, tutor: "quiz:typed", key: ["⏎"], keyText: "show choices" }),
    Object.assign({}, q, { ms: 2200, tutor: "quiz", nth: 1 }),
    Object.assign({}, q, { ms: 600, tutor: "quiz", nth: 1, key: ["b"], keyText: "answer" }),
    Object.assign({}, q, { ms: 2800, tutor: "feedback", nth: 1 }),
    Object.assign({}, q, { ms: 600, tutor: "feedback", nth: 1, key: ["⏎"], keyText: "next" }),
    Object.assign({}, q, { ms: 2800, tutor: "quiz", nth: 2 }),
    Object.assign({}, q, { ms: 600, tutor: "quiz", nth: 2, key: ["a"], keyText: "answer" }),
    Object.assign({}, q, { ms: 4200, tutor: "feedback", nth: 2 }),
  ];

  globalThis.SCENES = { learn: { chapter: "01-panes", states: learn }, quiz: { chapter: "01-panes", states: quiz } };
})();
