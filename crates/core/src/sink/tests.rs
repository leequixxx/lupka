use std::fs;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};

use super::*;

static NEXT_TEST_DIRECTORY: AtomicU64 = AtomicU64::new(0);

struct TestDirectory(PathBuf);

impl TestDirectory {
    fn new() -> Self {
        let sequence = NEXT_TEST_DIRECTORY.fetch_add(1, Ordering::Relaxed);
        let path =
            std::env::temp_dir().join(format!("lupka-sink-test-{}-{sequence}", std::process::id()));
        fs::create_dir_all(&path).expect("create test directory");
        Self(path)
    }

    fn join(&self, path: &str) -> PathBuf {
        self.0.join(path)
    }
}

impl Drop for TestDirectory {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

#[test]
fn markdown_sink_appends_the_expected_entry_and_creates_parent_directories() {
    let directory = TestDirectory::new();
    let path = directory.join("nested/Backlog.md");
    let sink = MarkdownSink::new(&path);

    assert_eq!(
        sink.add(&entry(Some("Images/target.png"))),
        Ok(AddOutcome::Added)
    );

    assert_eq!(
        fs::read_to_string(path).expect("read backlog"),
        "target :: цель 📷\n"
    );
}

#[test]
fn markdown_sink_omits_the_image_indicator_and_separates_an_unterminated_line() {
    let directory = TestDirectory::new();
    let path = directory.join("Backlog.md");
    fs::write(&path, "existing :: entry").expect("seed backlog");
    let sink = MarkdownSink::new(&path);

    assert_eq!(sink.add(&entry(None)), Ok(AddOutcome::Added));

    assert_eq!(
        fs::read_to_string(path).expect("read backlog"),
        "existing :: entry\ntarget :: цель\n"
    );
}

#[test]
fn markdown_sink_deduplicates_case_insensitive_lemma_prefixes_before_writing() {
    let directory = TestDirectory::new();
    let path = directory.join("Backlog.md");
    fs::write(&path, "Targeted :: уже сохранено\n").expect("seed backlog");
    let sink = MarkdownSink::new(&path);

    assert_eq!(sink.contains("target"), Ok(true));
    assert_eq!(
        sink.add(&entry(Some("Images/target.png"))),
        Ok(AddOutcome::Duplicate)
    );
    assert_eq!(
        fs::read_to_string(path).expect("read backlog"),
        "Targeted :: уже сохранено\n"
    );
}

#[test]
fn markdown_sink_reports_missing_and_unrelated_entries() {
    let directory = TestDirectory::new();
    let path = directory.join("Backlog.md");
    let sink = MarkdownSink::new(&path);

    assert_eq!(sink.contains("target"), Ok(false));
    fs::write(&path, "other :: запись\n").expect("seed backlog");
    assert_eq!(sink.contains("target"), Ok(false));
}

#[test]
fn markdown_sink_rejects_an_empty_lemma() {
    let directory = TestDirectory::new();
    let sink = MarkdownSink::new(directory.join("Backlog.md"));
    let mut entry = entry(None);
    entry.lemma = " \n ".to_owned();

    assert_eq!(
        sink.add(&entry),
        Err(SinkError::InvalidEntry(
            "lemma must not be empty".to_owned()
        ))
    );
}

#[test]
fn markdown_sink_keeps_each_entry_on_one_line() {
    let directory = TestDirectory::new();
    let path = directory.join("Backlog.md");
    let sink = MarkdownSink::new(&path);
    let mut entry = entry(None);
    entry.lemma = "  multi\nword  ".to_owned();
    entry.translation = "первая строка\nвторая   строка".to_owned();

    assert_eq!(sink.add(&entry), Ok(AddOutcome::Added));

    assert_eq!(
        fs::read_to_string(path).expect("read backlog"),
        "multi word :: первая строка вторая строка\n"
    );
}

#[test]
fn image_paths_use_sanitized_lemmas_without_escaping_the_images_directory() {
    let path = image_path_for_lemma(
        "/tmp/Lupka Images".to_owned(),
        "../../Coffee / tea".to_owned(),
    )
    .expect("create image path");

    assert_eq!(path, "/tmp/Lupka Images/coffee-tea.png");
    assert_eq!(
        Path::new(&path).file_name().and_then(|name| name.to_str()),
        Some("coffee-tea.png")
    );
}

#[test]
fn image_paths_support_unicode_and_provide_a_nonempty_fallback() {
    assert_eq!(
        image_path_for_lemma("Images".to_owned(), "Кошка".to_owned()).expect("Unicode path"),
        "Images/кошка.png"
    );
    assert_eq!(
        image_path_for_lemma("Images".to_owned(), "📷".to_owned()).expect("fallback path"),
        "Images/entry.png"
    );
}

fn entry(image_path: Option<&str>) -> LookupEntry {
    LookupEntry {
        lemma: "target".to_owned(),
        translation: "цель".to_owned(),
        part_of_speech: "noun".to_owned(),
        note: "A result or objective.".to_owned(),
        context: "left target right".to_owned(),
        source_app: "Test Game".to_owned(),
        image_path: image_path.map(str::to_owned),
        timestamp: "2026-12-02T12:00:00Z".to_owned(),
    }
}
