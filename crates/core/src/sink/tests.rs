use std::fs;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};

use super::*;

static NEXT_TEST_DIRECTORY: AtomicU64 = AtomicU64::new(0);

pub(super) struct TestDirectory(PathBuf);

impl TestDirectory {
    pub(super) fn new() -> Self {
        let sequence = NEXT_TEST_DIRECTORY.fetch_add(1, Ordering::Relaxed);
        let path =
            std::env::temp_dir().join(format!("lupka-sink-test-{}-{sequence}", std::process::id()));
        fs::create_dir_all(&path).expect("create test directory");
        Self(path)
    }

    pub(super) fn join(&self, path: &str) -> PathBuf {
        self.0.join(path)
    }
}

impl Drop for TestDirectory {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

#[test]
fn image_paths_use_stable_hashes_to_disambiguate_sanitization_collisions() {
    let first = image_path_for_lemma("Images".to_owned(), "foo/bar".to_owned())
        .expect("create first image path");
    let second = image_path_for_lemma("Images".to_owned(), "foo bar".to_owned())
        .expect("create second image path");

    assert_ne!(first, second);
    assert!(first.starts_with("Images/foo-bar-"));
    assert!(second.starts_with("Images/foo-bar-"));
    assert_eq!(
        first,
        image_path_for_lemma("Images".to_owned(), "foo/bar".to_owned())
            .expect("recreate first image path")
    );
}

#[test]
fn image_paths_use_sanitized_lemmas_without_escaping_the_images_directory() {
    let path = image_path_for_lemma(
        "/tmp/Lupka Images".to_owned(),
        "../../Coffee / tea".to_owned(),
    )
    .expect("create image path");

    let digest = Sha256::digest("../../coffee / tea".as_bytes());
    let filename = format!("coffee-tea-{digest:x}.png");
    assert_eq!(path, format!("/tmp/Lupka Images/{filename}"));
    assert_eq!(
        Path::new(&path).file_name().and_then(|name| name.to_str()),
        Some(filename.as_str())
    );
}

#[test]
fn image_paths_support_unicode_and_provide_a_nonempty_fallback() {
    let unicode_digest = Sha256::digest("кошка".as_bytes());
    assert_eq!(
        image_path_for_lemma("Images".to_owned(), "Кошка".to_owned()).expect("Unicode path"),
        format!("Images/кошка-{unicode_digest:x}.png")
    );
    let fallback_digest = Sha256::digest("📷".as_bytes());
    assert_eq!(
        image_path_for_lemma("Images".to_owned(), "📷".to_owned()).expect("fallback path"),
        format!("Images/entry-{fallback_digest:x}.png")
    );
}

pub(super) fn rich_entry() -> LookupEntry {
    LookupEntry {
        lemma: "Targeted, \"quoted\"".to_owned(),
        translation: "цель, \"точная\"\nвторая строка".to_owned(),
        part_of_speech: "noun, verb".to_owned(),
        note: "A \"quoted\" note".to_owned(),
        context: "left, target\nright".to_owned(),
        source_app: "Test \"Game\"".to_owned(),
        image_path: Some("Images/target.png".to_owned()),
        timestamp: "2026-12-02T12:00:00Z".to_owned(),
    }
}

pub(super) fn entry(image_path: Option<&str>) -> LookupEntry {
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
