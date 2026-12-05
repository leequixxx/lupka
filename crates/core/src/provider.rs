use std::time::Duration;

use reqwest::{Url, blocking::Client};
use serde::{Deserialize, Serialize};

use crate::{Translation, TranslationError, translation::parse_translation_response};

const REQUEST_TIMEOUT: Duration = Duration::from_secs(30);

#[cfg(test)]
mod mock_server;
#[cfg(test)]
mod tests;

#[derive(uniffi::Record)]
pub struct OpenAIProviderConfig {
    pub base_url: String,
    pub api_key: Option<String>,
    pub model: String,
    pub reasoning_effort: Option<String>,
}

#[derive(Debug, Clone, Eq, PartialEq, uniffi::Record)]
pub struct TranslationRequest {
    pub word: String,
    pub context: String,
    pub source: String,
    pub target: String,
}

#[derive(Serialize)]
struct ChatCompletionRequest<'a> {
    model: &'a str,
    #[serde(skip_serializing_if = "Option::is_none")]
    reasoning_effort: Option<&'a str>,
    messages: [ChatMessage<'a>; 2],
}

#[derive(Serialize)]
struct ChatMessage<'a> {
    role: &'a str,
    content: String,
}

#[derive(Serialize)]
struct PromptInput<'a> {
    word: &'a str,
    context: &'a str,
    source: &'a str,
    target: &'a str,
}

#[derive(Deserialize)]
struct ChatCompletionResponse {
    choices: Vec<ChatChoice>,
}

#[derive(Deserialize)]
struct ChatChoice {
    message: ChatResponseMessage,
}

#[derive(Deserialize)]
struct ChatResponseMessage {
    content: Option<String>,
}

#[uniffi::export]
pub fn translate_with_openai(
    config: OpenAIProviderConfig,
    request: TranslationRequest,
) -> Result<Translation, TranslationError> {
    validate_request(&request)?;
    let url = chat_completions_url(&config.base_url)?;
    if config
        .api_key
        .as_deref()
        .is_some_and(|key| key.trim().is_empty())
    {
        return Err(TranslationError::InvalidConfiguration(
            "apiKey must not be empty".to_owned(),
        ));
    }
    if config.model.trim().is_empty() {
        return Err(TranslationError::InvalidConfiguration(
            "model must not be empty".to_owned(),
        ));
    }
    let reasoning_effort = match config.reasoning_effort.as_deref() {
        Some(value) if value.trim().is_empty() => {
            return Err(TranslationError::InvalidConfiguration(
                "reasoningEffort must not be empty".to_owned(),
            ));
        }
        Some(value) => Some(value.trim()),
        None => None,
    };

    let client = Client::builder()
        .timeout(REQUEST_TIMEOUT)
        .build()
        .map_err(|_| {
            TranslationError::RequestFailed("could not initialize the HTTP client".to_owned())
        })?;
    let body = ChatCompletionRequest {
        model: &config.model,
        reasoning_effort,
        messages: [
            ChatMessage {
                role: "system",
                content: system_prompt(&request),
            },
            ChatMessage {
                role: "user",
                content: serde_json::to_string(&PromptInput {
                    word: &request.word,
                    context: &request.context,
                    source: &request.source,
                    target: &request.target,
                })
                .map_err(|_| {
                    TranslationError::RequestFailed("could not encode the prompt".to_owned())
                })?,
            },
        ],
    };

    let mut http_request = client.post(url);
    if let Some(api_key) = &config.api_key {
        http_request = http_request.bearer_auth(api_key);
    }
    let response = http_request.json(&body).send().map_err(|error| {
        let message = if error.is_timeout() {
            "the request timed out"
        } else if error.is_connect() {
            "could not connect to the provider"
        } else {
            "the request could not be sent"
        };
        TranslationError::RequestFailed(message.to_owned())
    })?;

    if !response.status().is_success() {
        return Err(TranslationError::HttpStatus(response.status().as_u16()));
    }

    let completion: ChatCompletionResponse = response.json().map_err(|_| {
        TranslationError::InvalidResponse("the completion envelope is not valid JSON".to_owned())
    })?;
    let content = completion
        .choices
        .into_iter()
        .next()
        .and_then(|choice| choice.message.content)
        .ok_or_else(|| {
            TranslationError::InvalidResponse("the first choice has no message content".to_owned())
        })?;

    parse_translation_response(&request.word, &content)
}

fn validate_request(request: &TranslationRequest) -> Result<(), TranslationError> {
    for (name, value) in [
        ("word", &request.word),
        ("source", &request.source),
        ("target", &request.target),
    ] {
        if value.trim().is_empty() {
            return Err(TranslationError::InvalidConfiguration(format!(
                "{name} must not be empty"
            )));
        }
    }
    Ok(())
}

fn chat_completions_url(base_url: &str) -> Result<Url, TranslationError> {
    let mut url = Url::parse(base_url.trim()).map_err(|_| {
        TranslationError::InvalidConfiguration("baseURL must be a valid URL".to_owned())
    })?;
    if !matches!(url.scheme(), "http" | "https") || url.host_str().is_none() {
        return Err(TranslationError::InvalidConfiguration(
            "baseURL must use HTTP or HTTPS and include a host".to_owned(),
        ));
    }
    if !url.username().is_empty()
        || url.password().is_some()
        || url.query().is_some()
        || url.fragment().is_some()
    {
        return Err(TranslationError::InvalidConfiguration(
            "baseURL must not contain credentials, a query, or a fragment".to_owned(),
        ));
    }

    let path = format!("{}/chat/completions", url.path().trim_end_matches('/'));
    url.set_path(&path);
    Ok(url)
}

fn system_prompt(request: &TranslationRequest) -> String {
    format!(
        "You translate words for language learners. Translate the supplied word as used in its context from {source} to {target}. Return only one JSON object with this schema: {{\"lemma\":\"dictionary form (infinitive / nominative singular / masculine)\",\"translation\":\"contextual translation, 1-3 words\",\"part_of_speech\":\"noun, masculine / verb / adjective ...\",\"note\":\"word form in the text or a nuance; may be empty\"}}. Use the original word as lemma when no better dictionary form is known. Do not wrap the JSON in Markdown.",
        source = request.source,
        target = request.target,
    )
}
