// build_deck.js - generates GPU_FFT_Capstone.pptx (speaker notes = narration).
// Usage: node build_deck.js [path/to/apply_theme.js]
const path = require("path");
const fs = require("fs");
const pptxgen = require("pptxgenjs");

const HERE = __dirname;
const ASSET = (n) => path.join(HERE, "assets", n + ".png");
const OUT = path.join(HERE, "GPU_FFT_Capstone.pptx");
const narration = JSON.parse(fs.readFileSync(path.join(HERE, "narration.json"), "utf8"));
const notesFor = (id) =>
  narration.find((s) => s.id === id).sentences.join(" ").replace(/CU FFT/g, "cuFFT");

const THEME = {
  name: "Spectrum",
  headFontFace: "Arial",
  bodyFontFace: "Calibri",
  colors: {
    dk1: "1A1D23", lt1: "FFFFFF", dk2: "0F3D3E", lt2: "EEF3F2",
    accent1: "13A89E", accent2: "F2A541", accent3: "E4572E",
    accent4: "7A8B99", accent5: "2D6A8F", accent6: "A3C9A8",
    hlink: "13A89E", folHlink: "2D6A8F",
  },
};

const pres = new pptxgen();
pres.layout = "LAYOUT_16x9"; // 10" x 5.625"
pres.title = "GPU Frequency-Domain Image Filtering";
pres.theme = { headFontFace: THEME.headFontFace, bodyFontFace: THEME.bodyFontFace };
const C = pres.SchemeColor;

// ---------------------------------------------------------------- layouts
pres.defineSlideMaster({
  title: "DARK_TITLE",
  background: { color: C.text1 },
  objects: [
    { placeholder: { options: { name: "title", type: "title", x: 0.6, y: 1.2, w: 5.4, h: 1.9,
        fontSize: 38, bold: true, color: C.background1, valign: "bottom", align: "left", margin: 0 }, text: "" } },
    { placeholder: { options: { name: "body", type: "body", x: 0.6, y: 3.25, w: 5.4, h: 0.9,
        fontSize: 18, color: C.accent1, valign: "top", margin: 0 }, text: "" } },
  ],
});
pres.defineSlideMaster({
  title: "CONTENT",
  background: { color: C.background1 },
  slideNumber: { x: 9.2, y: 5.25, w: 0.5, h: 0.25, fontSize: 10, color: C.accent4, align: "right" },
  objects: [
    { placeholder: { options: { name: "title", type: "title", x: 0.5, y: 0.3, w: 9.0, h: 0.75,
        fontSize: 30, bold: true, color: C.text1, valign: "middle", align: "left", margin: 0 }, text: "" } },
  ],
});

// ---------------------------------------------------------------- helpers
const txt = (slide, text, o) => slide.addText(text, { isTextBox: true, margin: 0, ...o });

function card(slide, x, y, w, h, fill, name) {
  slide.addShape(pres.shapes.ROUNDED_RECTANGLE, {
    x, y, w, h, rectRadius: 0.12, fill: { color: fill }, line: { color: fill }, objectName: name,
  });
}

function numberCircle(slide, n, x, y, d, fill) {
  slide.addShape(pres.shapes.OVAL, { x, y, w: d, h: d, fill: { color: fill }, line: { color: fill } });
  txt(slide, String(n), { x, y, w: d, h: d, fontSize: d > 0.6 ? 20 : 16, bold: true,
    color: C.background1, align: "center", valign: "middle" });
}

function picture(slide, name, x, y, size, label, labelColor) {
  slide.addImage({ path: ASSET(name), x, y, w: size, h: size, altText: label });
  if (label) {
    txt(slide, label, { x: x - 0.1, y: y + size + 0.06, w: size + 0.2, h: 0.28, fontSize: 12,
      color: labelColor || C.text1, align: "center" });
  }
}

let n = 0;
function content(section, title, id) {
  n += 1;
  const s = pres.addSlide({ masterName: "CONTENT", sectionTitle: section });
  s.addText(title, { placeholder: "title" });
  s.addNotes(notesFor(id));
  return s;
}

// ---------------------------------------------------------------- 1. title
pres.addSection({ title: "Introduction" });
{
  const s = pres.addSlide({ masterName: "DARK_TITLE", sectionTitle: "Introduction" });
  s.addText("GPU Frequency-Domain Image Filtering", { placeholder: "title" });
  s.addText("cuFFT  +  Thrust  +  custom CUDA kernels", { placeholder: "body" });
  txt(s, "GPU Programming Specialization  ·  Capstone Project", {
    x: 0.6, y: 4.6, w: 5.4, h: 0.35, fontSize: 13, color: C.accent4 });
  s.addImage({ path: ASSET("zone_input"), x: 6.25, y: 1.0, w: 3.3, h: 3.3, rounding: true,
    altText: "Zone plate test image", objectName: "Hero rings" });
  s.addNotes(notesFor("title"));
}

// ---------------------------------------------------------------- 2. idea
{
  const s = content("Introduction", "An image is a mix of waves", "idea");
  const y = 1.25, size = 2.2;
  picture(s, "noisy_input", 0.7, y, size, "1. Image (pixels)");
  picture(s, "noisy_spectrum", 3.9, y, size, "2. Its frequencies (FFT)");
  picture(s, "noisy_lp", 7.1, y, size, "3. Adjust, inverse FFT");
  for (const x of [3.0, 6.2]) {
    s.addShape(pres.shapes.LINE, { x, y: y + size / 2, w: 0.8, h: 0,
      line: { color: C.accent1, width: 2.5, endArrowType: "triangle" } });
  }
  card(s, 0.7, 4.2, 8.6, 0.75, C.background2, "Frequency key");
  txt(s, [
    { text: "Low frequencies ", options: { bold: true, color: C.accent1 } },
    { text: "= smooth shapes and lighting      ", options: { color: C.text1 } },
    { text: "High frequencies ", options: { bold: true, color: C.accent3 } },
    { text: "= edges, texture and noise", options: { color: C.text1 } },
  ], { x: 0.9, y: 4.2, w: 8.2, h: 0.75, fontSize: 15, valign: "middle" });
}

// ---------------------------------------------------------------- 3. why
{
  const s = content("Introduction", "Why filter in the frequency domain?", "why");
  card(s, 0.5, 1.3, 4.3, 2.9, C.background2, "Pixel domain card");
  txt(s, "Pixel domain (convolution)", { x: 0.8, y: 1.5, w: 3.7, h: 0.4, fontSize: 16, bold: true, color: C.text1 });
  txt(s, "O(N² · K²)", { x: 0.8, y: 2.05, w: 3.7, h: 1.0, fontSize: 44, bold: true, color: C.accent4, fontFace: "Arial" });
  txt(s, "Cost grows with the filter size K", { x: 0.8, y: 3.25, w: 3.7, h: 0.6, fontSize: 15, color: C.text1 });

  card(s, 5.2, 1.3, 4.3, 2.9, C.accent1, "Frequency domain card");
  txt(s, "Frequency domain (FFT)", { x: 5.5, y: 1.5, w: 3.7, h: 0.4, fontSize: 16, bold: true, color: C.background1 });
  txt(s, "O(N² · log N)", { x: 5.5, y: 2.05, w: 3.7, h: 1.0, fontSize: 44, bold: true, color: C.background1, fontFace: "Arial" });
  txt(s, "Same cost for any filter: 2 FFTs + 1 multiply per frequency", {
    x: 5.5, y: 3.25, w: 3.7, h: 0.75, fontSize: 15, color: C.background1 });

  txt(s, "FFTs are exactly the kind of work GPUs, and cuFFT, are built for.", {
    x: 0.5, y: 4.5, w: 9.0, h: 0.4, fontSize: 15, italic: true, color: C.text2 });
}

// ---------------------------------------------------------------- 4. filters
pres.addSection({ title: "How it works" });
{
  const s = content("How it works", "Seven filters, one formula each", "filters");
  const items = [
    ["gaussian-lp", "exp(−d²/2c²)", "Smooth, denoise"],
    ["gaussian-hp", "1 − exp(−d²/2c²)", "Edges, fine detail"],
    ["butterworth-lp", "1/(1+(d/c)^2n)", "Sharper low-pass"],
    ["butterworth-hp", "1/(1+(c/d)^2n)", "Sharper high-pass"],
    ["bandpass", "LP(c₂) − LP(c₁)", "Features of one size"],
    ["sharpen", "α + β · HP(d)", "Boost detail"],
    ["none", "1", "Round-trip self test"],
  ];
  const w = 2.05, h = 1.75, gap = 0.25;
  items.forEach(([name, formula, use], i) => {
    const x = 0.5 + (i % 4) * (w + gap), y = 1.25 + Math.floor(i / 4) * (h + gap);
    card(s, x, y, w, h, C.background2, "Filter " + name);
    txt(s, name, { x: x + 0.18, y: y + 0.18, w: w - 0.36, h: 0.35, fontSize: 15, bold: true, color: C.accent1 });
    txt(s, formula, { x: x + 0.18, y: y + 0.6, w: w - 0.36, h: 0.5, fontSize: 12, color: C.text1, fontFace: "Courier New" });
    txt(s, use, { x: x + 0.18, y: y + 1.15, w: w - 0.36, h: 0.4, fontSize: 14, color: C.text2 });
  });
  const x = 0.5 + 3 * (w + gap), y = 1.25 + h + gap;
  card(s, x, y, w, h, C.text2, "Formula key");
  txt(s, [
    { text: "H(d)", options: { bold: true, breakLine: true } },
    { text: "gain at distance d from the spectrum centre (cycles/pixel)" },
  ], { x: x + 0.18, y: y + 0.18, w: w - 0.36, h: h - 0.36, fontSize: 14, color: C.background1, valign: "top" });
}

// ---------------------------------------------------------------- 5. pipeline
{
  const s = content("How it works", "The GPU pipeline", "pipeline");
  const steps = [
    ["Copy to GPU", false], ["cuFFT R2C forward", true], ["Filter kernel × H(d)", true],
    ["cuFFT C2R inverse", true], ["Thrust min / max / mean", true], ["Kernel → 8-bit", true],
    ["Copy back, save", false],
  ];
  const d = 0.75, pitch = 1.3, x0 = 0.75, y = 1.45;
  steps.forEach(([label, gpu], i) => {
    const x = x0 + i * pitch;
    if (i < steps.length - 1) {
      s.addShape(pres.shapes.LINE, { x: x + d, y: y + d / 2, w: pitch - d, h: 0,
        line: { color: C.accent4, width: 1.5 } });
    }
    numberCircle(s, i + 1, x, y, d, gpu ? C.accent1 : C.accent4);
    txt(s, label, { x: x - 0.25, y: y + d + 0.12, w: d + 0.5, h: 0.75, fontSize: 13,
      color: C.text1, align: "center", valign: "top" });
  });
  txt(s, [
    { text: "■ ", options: { color: C.accent1 } }, { text: "runs on the GPU     ", options: { color: C.text1 } },
    { text: "■ ", options: { color: C.accent4 } }, { text: "PCIe copy", options: { color: C.text1 } },
  ], { x: 0.75, y: 3.2, w: 6, h: 0.3, fontSize: 12 });
  card(s, 0.5, 3.75, 9.0, 1.2, C.background2, "Diagnostics");
  txt(s, [
    { text: "Optional diagnostics", options: { bold: true, color: C.accent1, breakLine: true } },
    { text: "Centred spectrum images before and after filtering  ·  spectral energy kept (Thrust transform_reduce)  ·  every stage timed with CUDA events and logged to CSV",
      options: { color: C.text1 } },
  ], { x: 0.75, y: 3.85, w: 8.5, h: 1.0, fontSize: 14, valign: "middle" });
}

// ---------------------------------------------------------------- 6. details
{
  const s = content("How it works", "Three details that mattered", "details");
  const items = [
    ["Half spectrum", "R2C output keeps only w/2 + 1 columns. The full spectrum and its energy are rebuilt with F(u,v) = conj(F(−u,−v))."],
    ["Normalisation", "cuFFT's inverse does not divide by w·h. The 1/(w·h) factor is folded into the filter multiply, so there is no extra pass."],
    ["Plan reuse", "cuFFT plans are slow to create, so they are made once per image size and reused, after an untimed warm-up run."],
  ];
  items.forEach(([head, body], i) => {
    const x = 0.5 + i * 3.1, y = 1.3, w = 2.8, h = 3.6;
    card(s, x, y, w, h, C.background2, "Detail " + head);
    numberCircle(s, i + 1, x + 0.25, y + 0.25, 0.6, C.accent1);
    txt(s, head, { x: x + 0.25, y: y + 1.0, w: w - 0.5, h: 0.45, fontSize: 18, bold: true, color: C.text1 });
    txt(s, body, { x: x + 0.25, y: y + 1.5, w: w - 0.5, h: 1.95, fontSize: 14, color: C.text1, valign: "top" });
  });
}

// ---------------------------------------------------------------- 7. correctness
pres.addSection({ title: "Results" });
{
  const s = content("Results", "Checked against a CPU version", "correctness");
  card(s, 0.5, 1.3, 4.6, 3.0, C.text2, "Max error card");
  txt(s, "4 × 10⁻⁴", { x: 0.8, y: 1.6, w: 4.0, h: 1.2, fontSize: 60, bold: true, color: C.background1, fontFace: "Arial" });
  txt(s, "largest GPU vs CPU difference, in grey levels on a 0–255 scale", {
    x: 0.8, y: 2.95, w: 4.0, h: 0.9, fontSize: 15, color: C.background2 });
  const stats = [["20 / 20", "image × filter runs match the CPU DFT"],
                 ["6 / 6", "self tests pass, incl. odd and non-power-of-two sizes"]];
  stats.forEach(([big, small], i) => {
    const y = 1.3 + i * 1.6;
    card(s, 5.4, y, 4.1, 1.4, C.background2, "Stat " + big);
    txt(s, big, { x: 5.65, y: y + 0.1, w: 1.6, h: 1.2, fontSize: 32, bold: true, color: C.accent1, valign: "middle", fontFace: "Arial" });
    txt(s, small, { x: 7.3, y: y + 0.1, w: 2.0, h: 1.2, fontSize: 14, color: C.text1, valign: "middle" });
  });
  txt(s, "The filter formulas are shared __host__ __device__ functions, so CPU and GPU use identical math.", {
    x: 0.5, y: 4.55, w: 9.0, h: 0.4, fontSize: 14, italic: true, color: C.text2 });
}

// ---------------------------------------------------------------- 8. performance
{
  const s = content("Results", "Where the time goes (512×512, RTX 4060)", "performance");
  s.addChart(pres.charts.BAR, [{
    name: "Mean time (ms)",
    labels: ["Copy to GPU", "Forward FFT", "Filter kernel", "Inverse FFT", "Thrust + 8-bit", "Copy back"],
    values: [0.163, 0.071, 0.029, 0.048, 0.221, 0.307],
  }], {
    x: 0.4, y: 1.15, w: 5.6, h: 3.85, barDir: "bar", catAxisOrientation: "maxMin",
    chartColors: [THEME.colors.accent1], showValue: true, dataLabelPosition: "outEnd",
    dataLabelFormatCode: "0.000", dataLabelFontSize: 11, dataLabelColor: THEME.colors.dk1,
    dataLabelFontFace: "+mn-lt", catAxisLabelFontFace: "+mn-lt", valAxisLabelFontFace: "+mn-lt",
    catAxisLabelColor: THEME.colors.dk1, catAxisLabelFontSize: 12, valAxisHidden: true,
    valGridLine: { style: "none" }, catGridLine: { style: "none" }, showLegend: false,
    showTitle: true, title: "Mean time per stage (ms)", titleFontSize: 13, titleColor: THEME.colors.dk1,
    titleFontFace: "+mn-lt", valAxisMaxVal: 0.38, barGapWidthPct: 60,
  });
  const stats = [["0.84 ms", "per image, whole pipeline"], ["14%", "spent in the two FFTs"], ["56%", "spent copying CPU ↔ GPU"]];
  stats.forEach(([big, small], i) => {
    const y = 1.2 + i * 1.05;
    card(s, 6.3, y, 3.2, 0.9, i === 2 ? C.accent2 : C.background2, "Perf stat " + i);
    txt(s, big, { x: 6.5, y, w: 1.35, h: 0.9, fontSize: 24, bold: true, color: C.text1, valign: "middle", fontFace: "Arial" });
    txt(s, small, { x: 7.9, y, w: 1.5, h: 0.9, fontSize: 13, color: C.text1, valign: "middle" });
  });
  txt(s, "CPU check: ~830 ms, but it is a naive DFT for validation, not an optimised FFT library.", {
    x: 6.3, y: 4.4, w: 3.2, h: 0.75, fontSize: 11, italic: true, color: C.accent4, valign: "top" });
}

// ---------------------------------------------------------------- 9. results 1
{
  const s = content("Results", "Denoising: shapes under heavy noise", "results1");
  const tiles = [["noisy_input", "Input"], ["noisy_lp", "Gaussian low-pass"],
                 ["noisy_hp", "Gaussian high-pass"], ["noisy_sharpen", "Sharpen"]];
  tiles.forEach(([img, label], i) => picture(s, img, 0.5 + i * 2.3, 1.3, 2.05, label));
  card(s, 0.5, 4.05, 9.0, 0.85, C.background2, "Takeaway");
  txt(s, "Low-pass removes the noise and keeps the shapes. High-pass keeps only outlines. Sharpen crisps the edges but amplifies the noise too.", {
    x: 0.75, y: 4.05, w: 8.5, h: 0.85, fontSize: 14, color: C.text1, valign: "middle" });
}

// ---------------------------------------------------------------- 10. results 2
{
  const s = content("Results", "Every frequency at once, and periodic noise", "results2");
  const rows = [
    ["Zone plate", "all frequencies", [["zone_input", "Input"], ["zone_blp", "Butterworth LP"], ["zone_bandpass", "Band-pass"], ["zone_hp", "Gaussian HP"]]],
    ["Stripes", "periodic interference (zoomed in)", [["stripes_input_zoom", "Input"], ["stripes_spectrum", "Spectrum"], ["stripes_lp_zoom", "Gaussian LP"], ["stripes_hp_zoom", "Gaussian HP"]]],
  ];
  rows.forEach(([name, sub, tiles], r) => {
    const y = 1.15 + r * 2.15;
    txt(s, [{ text: name, options: { bold: true, fontSize: 18, color: C.text1, breakLine: true } },
            { text: sub, options: { fontSize: 13, color: C.accent4 } }],
        { x: 0.5, y, w: 1.6, h: 1.6, valign: "middle" });
    tiles.forEach(([img, label], i) => {
      s.addImage({ path: ASSET(img), x: 2.2 + i * 1.85, y, w: 1.6, h: 1.6, altText: label });
      txt(s, label, { x: 2.1 + i * 1.85, y: y + 1.63, w: 1.8, h: 0.27, fontSize: 11, color: C.text1, align: "center" });
    });
  });
}

// ---------------------------------------------------------------- 11. lessons
pres.addSection({ title: "Wrap-up" });
{
  const s = content("Wrap-up", "What I learned", "lessons");
  const items = [
    ["Symmetry is subtle", "Real-to-complex FFTs need careful handling of the mirrored half and its edge columns."],
    ["Read the docs closely", "cuFFT's unnormalised inverse changes results by a factor of w·h."],
    ["Measure every stage", "I expected the FFT to dominate. Memory transfers did."],
    ["Share the math", "One set of __host__ __device__ formulas made the CPU reference trustworthy."],
  ];
  items.forEach(([head, body], i) => {
    const x = 0.5 + (i % 2) * 4.7, y = 1.3 + Math.floor(i / 2) * 1.85, w = 4.3, h = 1.6;
    card(s, x, y, w, h, C.background2, "Lesson " + (i + 1));
    numberCircle(s, i + 1, x + 0.25, y + 0.25, 0.55, C.accent1);
    txt(s, head, { x: x + 1.0, y: y + 0.25, w: w - 1.2, h: 0.4, fontSize: 17, bold: true, color: C.text1 });
    txt(s, body, { x: x + 1.0, y: y + 0.7, w: w - 1.2, h: 0.8, fontSize: 14, color: C.text1, valign: "top" });
  });
}

// ---------------------------------------------------------------- 12. next steps
{
  const s = pres.addSlide({ masterName: "DARK_TITLE", sectionTitle: "Wrap-up" });
  s.addText("Next steps", { placeholder: "title" });
  s.addText("Thank you for watching", { placeholder: "body" });
  txt(s, [
    { text: "Batched cuFFT plans + CUDA streams + pinned memory", options: { bullet: true, breakLine: true } },
    { text: "Colour images", options: { bullet: true, breakLine: true } },
    { text: "Automatic notch filters for periodic noise", options: { bullet: true } },
  ], { x: 6.0, y: 1.6, w: 3.5, h: 2.0, fontSize: 16, color: C.background1, paraSpaceAfter: 10, valign: "top" });
  txt(s, "Code, build files, logs and results are in the GitHub repository.", {
    x: 6.0, y: 3.9, w: 3.5, h: 0.8, fontSize: 13, color: C.accent4, valign: "top" });
  s.addNotes(notesFor("next"));
}

// ---------------------------------------------------------------- write
(async () => {
  await pres.writeFile({ fileName: OUT });
  const applyThemePath = process.argv[2];
  if (applyThemePath) {
    const { applyTheme } = require(applyThemePath);
    await applyTheme(OUT, THEME);
  }
  console.log("wrote " + OUT);
})();
