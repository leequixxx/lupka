mod crop;
mod provider;
mod sink;
mod translation;

pub use crop::{CropError, ImageRect, PixelRect, word_crop_rect};
pub use provider::{OpenAIProviderConfig, TranslationRequest, translate_with_openai};
pub use sink::{
    AddOutcome, CsvSink, JsonSink, JsonlSink, LookupEntry, MarkdownSink, Sink, SinkError,
    available_image_path_for_lemma, csv_sink_add, csv_sink_contains, image_path_for_lemma,
    json_sink_add, json_sink_contains, jsonl_sink_add, jsonl_sink_contains, markdown_sink_add,
    markdown_sink_contains,
};
pub use translation::{Translation, TranslationError};

uniffi::setup_scaffolding!();

#[derive(Debug, Eq, PartialEq, uniffi::Record)]
pub struct CoreInfo {
    pub name: String,
    pub version: String,
}

#[uniffi::export]
pub fn core_info() -> CoreInfo {
    CoreInfo {
        name: "Lupka".to_owned(),
        version: env!("CARGO_PKG_VERSION").to_owned(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn core_info_matches_the_package() {
        assert_eq!(
            core_info(),
            CoreInfo {
                name: "Lupka".to_owned(),
                version: env!("CARGO_PKG_VERSION").to_owned(),
            }
        );
    }
}
