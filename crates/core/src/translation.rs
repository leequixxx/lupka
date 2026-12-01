use std::fmt;

use serde::Deserialize;

#[cfg(test)]
mod tests;

#[derive(Debug, Eq, PartialEq, uniffi::Record)]
pub struct Translation {
    pub lemma: String,
    pub translation: String,
    pub part_of_speech: String,
    pub note: String,
}

#[derive(Debug, Clone, Eq, PartialEq, uniffi::Error)]
pub enum TranslationError {
    InvalidConfiguration(String),
    RequestFailed(String),
    HttpStatus(u16),
    InvalidResponse(String),
}

impl fmt::Display for TranslationError {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::InvalidConfiguration(message) => {
                write!(
                    formatter,
                    "Invalid translation provider configuration: {message}"
                )
            }
            Self::RequestFailed(message) => {
                write!(formatter, "Translation request failed: {message}")
            }
            Self::HttpStatus(status) => {
                write!(formatter, "Translation provider returned HTTP {status}")
            }
            Self::InvalidResponse(message) => {
                write!(
                    formatter,
                    "Translation provider returned an invalid response: {message}"
                )
            }
        }
    }
}

impl std::error::Error for TranslationError {}

#[derive(Default, Deserialize)]
#[serde(default)]
struct RawTranslation {
    lemma: Option<String>,
    translation: Option<String>,
    part_of_speech: Option<String>,
    note: Option<String>,
}

pub(crate) fn parse_translation_response(
    original_word: &str,
    response: &str,
) -> Result<Translation, TranslationError> {
    let raw = response
        .match_indices('{')
        .find_map(|(start, _)| {
            serde_json::Deserializer::from_str(&response[start..])
                .into_iter::<RawTranslation>()
                .next()
                .and_then(Result::ok)
        })
        .ok_or_else(|| {
            TranslationError::InvalidResponse(
                "no valid translation JSON object was found".to_owned(),
            )
        })?;

    Ok(Translation {
        lemma: raw
            .lemma
            .filter(|lemma| !lemma.trim().is_empty())
            .unwrap_or_else(|| original_word.to_owned()),
        translation: raw.translation.unwrap_or_default(),
        part_of_speech: raw.part_of_speech.unwrap_or_default(),
        note: raw.note.unwrap_or_default(),
    })
}
