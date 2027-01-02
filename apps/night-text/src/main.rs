//! night-text: open a text file, edit it, save it. Nothing else.
use eframe::egui::{self, text::CCursor, text::CCursorRange, Color32, FontFamily, FontId, Key, Modifiers, RichText};
use std::{fs, io::Write, path::{Path, PathBuf}, time::{Duration, Instant, SystemTime}};

const BG: Color32 = Color32::from_rgb(0x14, 0x14, 0x14);
const BAR: Color32 = Color32::from_rgb(0x1c, 0x1c, 0x1c);
const TEXT: Color32 = Color32::from_rgb(0xed, 0xed, 0xed);
const DIM: Color32 = Color32::from_rgb(0x8a, 0x8a, 0x8a);
const ACCENT: Color32 = Color32::from_rgb(0xff, 0x4d, 0x4d);
const MAX: u64 = 4_000_000;

struct Doc { text: String, enc: &'static encoding_rs::Encoding, bom: bool, crlf: bool }

/// None: the file is binary, leave it to another program.
fn decode(raw: &[u8]) -> Option<Doc> {
    let (body, bom) = match raw.strip_prefix(b"\xef\xbb\xbf") { Some(b) => (b, true), None => (raw, false) };
    let (text, enc) = if let Some((e, n)) = encoding_rs::Encoding::for_bom(raw).filter(|(e, _)| *e != encoding_rs::UTF_8) {
        (e.decode_without_bom_handling(&raw[n..]).0.into_owned(), e)
    } else if body.contains(&0) {
        return None;
    } else {
        match std::str::from_utf8(body) {
            Ok(s) => (s.to_owned(), encoding_rs::UTF_8),
            // old Cyrillic files from Windows
            Err(_) => (encoding_rs::WINDOWS_1251.decode_without_bom_handling(body).0.into_owned(), encoding_rs::WINDOWS_1251),
        }
    };
    let crlf = text.contains("\r\n");
    Some(Doc { text: if crlf { text.replace("\r\n", "\n") } else { text }, enc, bom, crlf })
}

/// Returns bytes and encoding. Switches to UTF-8 when the old encoding cannot hold the text.
fn encode(text: &str, enc: &'static encoding_rs::Encoding, bom: bool, crlf: bool) -> (Vec<u8>, &'static encoding_rs::Encoding) {
    let t = if crlf { text.replace('\n', "\r\n") } else { text.to_owned() };
    if enc == encoding_rs::UTF_16LE || enc == encoding_rs::UTF_16BE {
        let le = enc == encoding_rs::UTF_16LE;
        let mut v: Vec<u8> = if le { vec![0xff, 0xfe] } else { vec![0xfe, 0xff] };
        for u in t.encode_utf16() { v.extend(if le { u.to_le_bytes() } else { u.to_be_bytes() }); }
        return (v, enc);
    }
    if enc != encoding_rs::UTF_8 {
        let (b, _, lost) = enc.encode(&t);
        if !lost { return (b.into_owned(), enc); }
    }
    let mut v = if bom { b"\xef\xbb\xbf".to_vec() } else { vec![] };
    v.extend(t.as_bytes());
    (v, encoding_rs::UTF_8)
}

/// Writes a temporary file next to the original and swaps them, so a crash keeps the old text.
fn write_safe(path: &Path, data: &[u8]) -> std::io::Result<()> {
    let real = fs::canonicalize(path).unwrap_or_else(|_| path.to_owned());
    let dir = real.parent().unwrap_or(Path::new("."));
    let tmp = dir.join(format!(".{}.{}.tmp", real.file_name().unwrap_or_default().to_string_lossy(), std::process::id()));
    let atomic = (|| {
        let mut f = fs::OpenOptions::new().write(true).create_new(true).open(&tmp)?;
        f.write_all(data)?;
        if let Ok(m) = fs::metadata(&real) {
            if m.permissions().readonly() { return Err(std::io::ErrorKind::PermissionDenied.into()); }
            f.set_permissions(m.permissions())?;
        }
        f.sync_all()?;
        fs::rename(&tmp, &real)
    })();
    if let Err(e) = atomic {
        let _ = fs::remove_file(&tmp);
        // the folder is read-only but the file itself is writable
        if dir.join(".").exists() && !fs::metadata(&real).map(|m| m.permissions().readonly()).unwrap_or(true) {
            return fs::write(&real, data);
        }
        return Err(e);
    }
    Ok(())
}

fn mtime(p: &Path) -> Option<SystemTime> { fs::metadata(p).and_then(|m| m.modified()).ok() }

struct App {
    path: PathBuf, doc: Doc, saved: String, dirty: bool, seen: Option<SystemTime>, checked: Instant,
    size: f32, mono: bool, find: Option<String>, jump: Option<CCursorRange>, cursor: usize,
    focus_find: bool, focus_text: bool, asking: bool, quit: bool, clash: bool, note: String, title: String,
}

impl App {
    fn cfg() -> PathBuf { PathBuf::from(std::env::var("HOME").unwrap_or_default()).join(".config/night-text") }

    fn new(path: PathBuf, doc: Doc) -> Self {
        let c = fs::read_to_string(Self::cfg()).unwrap_or_default();
        let mut w = c.split_whitespace();
        let size = w.next().and_then(|s| s.parse().ok()).filter(|s| (9.0..=40.0).contains(s)).unwrap_or(15.0);
        let mono = w.next() != Some("sans");
        Self { seen: mtime(&path), saved: doc.text.clone(), path, doc, dirty: false, checked: Instant::now(), size, mono, find: None, jump: None,
               cursor: 0, focus_find: false, focus_text: true, asking: false, quit: false, clash: false, note: String::new(), title: String::new() }
    }
    fn name(&self) -> String { self.path.file_name().unwrap_or_default().to_string_lossy().into_owned() }
    fn keep(&self) { let _ = fs::write(Self::cfg(), format!("{} {}\n", self.size, if self.mono { "mono" } else { "sans" })); }

    fn save(&mut self) -> bool {
        // another program changed the file: warn first, write on the second attempt
        if mtime(&self.path) != self.seen && !self.clash {
            self.clash = true;
            self.note = "Another program changed this file. Press Ctrl+S again to overwrite it".into();
            return false;
        }
        let (data, enc) = encode(&self.doc.text, self.doc.enc, self.doc.bom, self.doc.crlf);
        match write_safe(&self.path, &data) {
            Ok(()) => {
                self.note = if enc != self.doc.enc { "Saved as UTF-8".into() } else { "Saved".into() };
                self.doc.enc = enc; self.saved = self.doc.text.clone(); self.dirty = false; self.clash = false; self.seen = mtime(&self.path);
                true
            }
            Err(e) => {
                self.note = if e.kind() == std::io::ErrorKind::PermissionDenied { "No permission to write this file".into() } else { format!("Could not save: {e}") };
                false
            }
        }
    }

    fn watch(&mut self) {
        if self.checked.elapsed() < Duration::from_secs(1) { return; }
        self.checked = Instant::now();
        let now = mtime(&self.path);
        if now == self.seen || self.dirty { return; }
        if let Some(d) = fs::read(&self.path).ok().and_then(|r| decode(&r)) {
            self.saved = d.text.clone(); self.doc = d; self.seen = now; self.note = "Reloaded from disk".into();
        }
    }

    fn search(&mut self, back: bool) {
        let Some(q) = self.find.as_ref().filter(|q| !q.is_empty()) else { return };
        let low = |s: &str| s.chars().map(|c| c.to_lowercase().next().unwrap_or(c)).collect::<Vec<_>>();
        let (hay, pin) = (low(&self.doc.text), low(q));
        let hits: Vec<usize> = if hay.len() < pin.len() { vec![] } else { (0..=hay.len() - pin.len()).filter(|&i| hay[i..].starts_with(&pin)).collect() };
        if hits.is_empty() { self.note = "Not found".into(); return; }
        let k = if back { hits.iter().rposition(|&i| i + pin.len() < self.cursor).unwrap_or(hits.len() - 1) }
                else { hits.iter().position(|&i| i >= self.cursor).unwrap_or(0) };
        self.note = format!("{} of {}", k + 1, hits.len());
        self.cursor = hits[k] + pin.len();
        self.jump = Some(CCursorRange::two(CCursor::new(hits[k]), CCursor::new(hits[k] + pin.len())));
    }
}

fn flat(ui: &mut egui::Ui, t: &str, tip: &str) -> bool {
    ui.add(egui::Button::new(RichText::new(t).color(Color32::from_rgb(0xd6, 0xd6, 0xda)).size(13.0)).corner_radius(7.0).frame(false))
        .on_hover_cursor(egui::CursorIcon::PointingHand).on_hover_text(tip).clicked()
}

impl eframe::App for App {
    fn clear_color(&self, _: &egui::Visuals) -> [f32; 4] { BG.to_normalized_gamma_f32() }

    fn update(&mut self, ctx: &egui::Context, _: &mut eframe::Frame) {
        self.watch();
        ctx.request_repaint_after(Duration::from_secs(1));
        let hit = |m, k| ctx.input_mut(|i| i.consume_key(m, k));
        if hit(Modifiers::COMMAND, Key::S) { self.save(); }
        if hit(Modifiers::COMMAND, Key::F) { self.find.get_or_insert_default(); self.focus_find = true; }
        if hit(Modifiers::COMMAND, Key::Plus) || hit(Modifiers::COMMAND, Key::Equals) { self.size = (self.size + 1.0).min(40.0); self.keep(); }
        if hit(Modifiers::COMMAND, Key::Minus) { self.size = (self.size - 1.0).max(9.0); self.keep(); }
        if hit(Modifiers::COMMAND, Key::Num0) { self.size = 15.0; self.keep(); }
        let mut close = hit(Modifiers::COMMAND, Key::W) || hit(Modifiers::COMMAND, Key::Q);
        if hit(Modifiers::NONE, Key::Escape) {
            if self.asking { self.asking = false } else if self.find.take().is_some() { self.focus_text = true; self.note.clear() } else { close = true }
        }
        if close { ctx.send_viewport_cmd(egui::ViewportCommand::Close); }
        if ctx.input(|i| i.viewport().close_requested()) && self.dirty && !self.quit {
            ctx.send_viewport_cmd(egui::ViewportCommand::CancelClose);
            self.asking = true;
        }
        let title = format!("{}{}", if self.dirty { "● " } else { "" }, self.name());
        if title != self.title { ctx.send_viewport_cmd(egui::ViewportCommand::Title(title.clone())); self.title = title; }

        let bar = egui::Frame::new().fill(BAR).inner_margin(egui::Margin::symmetric(14, 8));
        egui::TopBottomPanel::top("top").frame(bar).show_separator_line(false).show(ctx, |ui| ui.horizontal(|ui| {
            ui.set_min_height(24.0);
            ui.label(RichText::new(self.name()).strong().size(13.5).color(Color32::from_rgb(0xf2, 0xf2, 0xf5)));
            if self.dirty { ui.label(RichText::new("●").size(9.0).color(ACCENT)).on_hover_text("Unsaved changes"); }
            ui.with_layout(egui::Layout::right_to_left(egui::Align::Center), |ui| {
                ui.spacing_mut().item_spacing.x = 10.0;
                if flat(ui, "Save", "Ctrl+S") { self.save(); }
                if flat(ui, if self.mono { "Regular font" } else { "Mono font" }, "Switch the font") { self.mono = !self.mono; self.keep(); }
                if self.find.is_some() {
                    if flat(ui, "×", "Esc") { self.find = None; self.focus_text = true; return; }
                    if flat(ui, "›", "Next, Enter") { self.search(false); }
                    if flat(ui, "‹", "Previous, Shift+Enter") { self.search(true); }
                    let q = self.find.as_mut().unwrap();
                    let r = ui.add(egui::TextEdit::singleline(q).hint_text("Find").desired_width(170.0).margin(egui::Margin::symmetric(8, 4)));
                    if std::mem::take(&mut self.focus_find) { r.request_focus(); }
                    if r.changed() { self.cursor = 0; self.search(false); }
                    if r.lost_focus() && ui.input(|i| i.key_pressed(Key::Enter)) {
                        let back = ui.input(|i| i.modifiers.shift);
                        self.search(back); r.request_focus();
                    }
                } else if flat(ui, "Search", "Ctrl+F") { self.find = Some(String::new()); self.focus_find = true; }
            });
        }));

        egui::TopBottomPanel::bottom("bottom").frame(egui::Frame::new().fill(BAR).inner_margin(egui::Margin::symmetric(14, 5))).show_separator_line(false).show(ctx, |ui| ui.horizontal(|ui| {
            let t = &self.doc.text;
            let enc = match self.doc.enc.name() { "windows-1251" => "Windows-1251", n => n };
            ui.label(RichText::new(format!("{} lines   ·   {} words   ·   {} characters   ·   {}", t.split('\n').count(), t.split_whitespace().count(), t.chars().count(), enc)).size(11.5).color(DIM));
            ui.with_layout(egui::Layout::right_to_left(egui::Align::Center), |ui| ui.label(RichText::new(&self.note).size(11.5).color(if self.clash { Color32::from_rgb(0xff, 0x32, 0x47) } else { DIM })));
        }));

        egui::CentralPanel::default().frame(egui::Frame::new().fill(BG)).show(ctx, |ui| {
            egui::ScrollArea::vertical().auto_shrink(false).show(ui, |ui| {
                let font = FontId::new(self.size, if self.mono { FontFamily::Monospace } else { FontFamily::Proportional });
                let room = ui.available_height();
                let id = egui::Id::new("text");
                let line = self.size * 1.5;
                let mut lay = |ui: &egui::Ui, t: &str, w: f32| {
                    let mut job = egui::text::LayoutJob::default();
                    job.wrap.max_width = w;
                    job.append(t, 0.0, egui::TextFormat { font_id: font.clone(), color: TEXT, line_height: Some(line), valign: egui::Align::Center, ..Default::default() });
                    ui.fonts(|f| f.layout_job(job))
                };
                let out = egui::TextEdit::multiline(&mut self.doc.text).id(id).font(font.clone()).layouter(&mut lay).frame(false).text_color(TEXT).lock_focus(true)
                    .desired_width(f32::INFINITY).min_size(egui::vec2(0.0, room)).margin(egui::Margin { left: 22, right: 22, top: 16, bottom: 40 }).show(ui);
                if out.response.changed() { self.dirty = self.doc.text != self.saved; self.note.clear(); self.clash = false; }
                if std::mem::take(&mut self.focus_text) { out.response.request_focus(); }
                if let Some(r) = self.jump.take() {
                    let mut st = out.state.clone();
                    st.cursor.set_char_range(Some(r)); st.store(ui.ctx(), id);
                    let at = out.galley.pos_from_ccursor(r.primary).translate(out.galley_pos.to_vec2());
                    ui.scroll_to_rect(at.expand2(egui::vec2(0.0, 80.0)), None);
                    // keep the match highlighted while the search field has focus
                    let a = out.galley.pos_from_ccursor(r.secondary).translate(out.galley_pos.to_vec2());
                    ui.ctx().data_mut(|d| d.insert_temp(egui::Id::new("hit"), (egui::Rect::from_two_pos(a.min, at.max)).translate(-out.galley_pos.to_vec2())));
                } else if self.find.is_none() {
                    if let Some(c) = out.cursor_range { self.cursor = c.primary.ccursor.index; }
                    ui.ctx().data_mut(|d| d.remove::<egui::Rect>(egui::Id::new("hit")));
                }
                if let Some(h) = ui.ctx().data(|d| d.get_temp::<egui::Rect>(egui::Id::new("hit"))) {
                    ui.painter().rect_stroke(h.translate(out.galley_pos.to_vec2()).expand(2.0), 3.0, egui::Stroke::new(1.5_f32, ACCENT), egui::StrokeKind::Outside);
                }
            });
        });

        if self.asking {
            egui::Modal::new("ask".into()).frame(egui::Frame::window(&ctx.style()).inner_margin(18.0_f32)).show(ctx, |ui| {
                ui.set_width(300.0);
                ui.label(RichText::new("Save changes?").strong().size(15.0));
                ui.add_space(4.0);
                ui.label(RichText::new(self.name()).color(DIM));
                ui.add_space(12.0);
                ui.horizontal(|ui| {
                    if ui.button("Save").clicked() {
                        if self.save() { self.quit = true; ctx.send_viewport_cmd(egui::ViewportCommand::Close); } else { self.asking = false; }
                    }
                    if ui.button("Don't save").clicked() { self.quit = true; ctx.send_viewport_cmd(egui::ViewportCommand::Close); }
                    if ui.button("Cancel").clicked() { self.asking = false; }
                });
            });
        }
    }
}

fn style(ctx: &egui::Context) {
    let mut f = egui::FontDefinitions::default();
    for (fam, files) in [
        (FontFamily::Proportional, ["/usr/share/fonts/inter/InterVariable.ttf", "/usr/share/fonts/opentype/inter/Inter-Regular.otf"]),
        (FontFamily::Monospace, ["/usr/share/fonts/TTF/GeistMonoNerdFont-Regular.ttf", "/usr/share/fonts/OTF/GeistMonoNerdFont-Regular.otf"]),
    ] {
        if let Some(b) = files.iter().find_map(|p| fs::read(p).ok()) {
            let n = format!("{fam}");
            f.font_data.insert(n.clone(), egui::FontData::from_owned(b).into());
            f.families.get_mut(&fam).unwrap().insert(0, n);
        }
    }
    ctx.set_fonts(f);
    ctx.set_theme(egui::Theme::Dark);
    ctx.style_mut(|s| {
        let v = &mut s.visuals;
        v.panel_fill = BG; v.extreme_bg_color = Color32::from_rgb(0x2b, 0x2b, 0x2b);
        v.window_fill = Color32::from_rgb(0x1f, 0x1f, 0x1f); v.window_stroke = egui::Stroke::new(1.0_f32, Color32::from_white_alpha(30));
        v.window_corner_radius = 12.0.into(); v.window_shadow = egui::Shadow::NONE; v.popup_shadow = egui::Shadow::NONE;
        v.selection.bg_fill = Color32::from_rgb(0x4a, 0x20, 0x23); v.selection.stroke = egui::Stroke::new(1.0_f32, TEXT);
        v.text_cursor.stroke = egui::Stroke::new(1.5_f32, ACCENT); v.text_cursor.blink = false;
        v.widgets.inactive.weak_bg_fill = Color32::from_rgb(0x33, 0x33, 0x33);
        v.widgets.hovered.weak_bg_fill = Color32::from_rgb(0x40, 0x40, 0x40);
        for w in [&mut v.widgets.inactive, &mut v.widgets.hovered, &mut v.widgets.active] { w.corner_radius = 7.0.into(); w.bg_stroke = egui::Stroke::NONE; w.expansion = 0.0; }
        s.spacing.button_padding = egui::vec2(10.0, 5.0);
    });
}

fn main() {
    let args: Vec<PathBuf> = std::env::args_os().skip(1).map(PathBuf::from).collect();
    // several files: one window each
    for p in args.iter().skip(1) { let _ = std::process::Command::new(std::env::current_exe().unwrap()).arg(p).spawn(); }
    let path = args.into_iter().next().unwrap_or_else(|| {
        let dir = PathBuf::from(std::env::var("HOME").unwrap_or_default()).join("Documents");
        (1..).map(|i| dir.join(if i == 1 { "Note.txt".into() } else { format!("Note {i}.txt") })).find(|p| !p.exists()).unwrap()
    });
    let big = fs::metadata(&path).map(|m| m.len() > MAX).unwrap_or(false);
    let doc = if big { None } else {
        match fs::read(&path) {
            Ok(raw) => decode(&raw),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Some(Doc { text: String::new(), enc: encoding_rs::UTF_8, bom: false, crlf: false }),
            Err(_) => None,
        }
    };
    let Some(doc) = doc else {
        use std::os::unix::process::CommandExt;
        let _ = std::process::Command::new("code").arg(&path).exec();
        return;
    };
    let app = App::new(path, doc);
    let vp = egui::ViewportBuilder::default().with_app_id("night-text").with_title(app.name()).with_inner_size([820.0, 620.0]).with_min_inner_size([320.0, 200.0]);
    let r = eframe::run_native("night-text", eframe::NativeOptions { viewport: vp, ..Default::default() }, Box::new(|cc| { style(&cc.egui_ctx); Ok(Box::new(app)) }));
    if let Err(e) = r { eprintln!("night-text: {e}"); std::process::exit(1); }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn round(raw: &[u8]) -> Vec<u8> { let d = decode(raw).unwrap(); encode(&d.text, d.enc, d.bom, d.crlf).0 }
    #[test] fn bytes_survive() {
        let cp = encoding_rs::WINDOWS_1251.encode("\u{41f}\u{440}\u{438}\u{432}\u{435}\u{442}, \u{43c}\u{438}\u{440}\r\n\u{441}\u{442}\u{440}\u{43e}\u{43a}\u{430}").0.into_owned();
        for raw in ["\u{41f}\u{440}\u{438}\u{432}\u{435}\u{442}\n".as_bytes(), b"", b"a\r\nb\r\n", b"\xef\xbb\xbfhi", &cp, b"\xff\xfeA\0\x1f\x04"] { assert_eq!(round(raw), raw); }
        assert!(decode(b"\x7fELF\0\0\xff").is_none());
    }
    #[test] fn old_encoding_grows() { assert_eq!(encode("\u{434}\u{430} 🙂", encoding_rs::WINDOWS_1251, false, false), ("\u{434}\u{430} 🙂".as_bytes().to_vec(), encoding_rs::UTF_8)); }
    #[test] fn safe_write() {
        use std::os::unix::fs::PermissionsExt;
        let d = std::env::temp_dir().join(format!("nt{}", std::process::id())); fs::create_dir(&d).unwrap();
        let (f, l) = (d.join("a.txt"), d.join("l.txt")); fs::write(&f, "1").unwrap(); fs::set_permissions(&f, fs::Permissions::from_mode(0o640)).unwrap();
        std::os::unix::fs::symlink(&f, &l).unwrap(); write_safe(&l, b"22").unwrap();
        assert_eq!(fs::read(&f).unwrap(), b"22"); assert!(fs::symlink_metadata(&l).unwrap().is_symlink());
        assert_eq!(fs::metadata(&f).unwrap().permissions().mode() & 0o777, 0o640); assert_eq!(fs::read_dir(&d).unwrap().count(), 2); fs::remove_dir_all(d).unwrap();
    }
}
