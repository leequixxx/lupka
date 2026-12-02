use std::fmt;

#[cfg(test)]
mod tests;

const MINIMUM_WORD_CROP_SIDE: f64 = 260.0;

#[derive(Debug, Clone, Copy, PartialEq, uniffi::Record)]
pub struct ImageRect {
    pub x: f64,
    pub y: f64,
    pub width: f64,
    pub height: f64,
}

#[derive(Debug, Clone, Copy, Eq, PartialEq, uniffi::Record)]
pub struct PixelRect {
    pub x: u32,
    pub y: u32,
    pub width: u32,
    pub height: u32,
}

#[derive(Debug, Clone, Eq, PartialEq, uniffi::Error)]
pub enum CropError {
    InvalidGeometry(String),
}

impl fmt::Display for CropError {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::InvalidGeometry(message) => write!(formatter, "Invalid crop geometry: {message}"),
        }
    }
}

impl std::error::Error for CropError {}

#[uniffi::export]
pub fn word_crop_rect(
    word: ImageRect,
    frame_width: u32,
    frame_height: u32,
) -> Result<PixelRect, CropError> {
    if frame_width == 0 || frame_height == 0 {
        return Err(CropError::InvalidGeometry(
            "the captured frame must not be empty".to_owned(),
        ));
    }
    if ![word.x, word.y, word.width, word.height]
        .into_iter()
        .all(f64::is_finite)
        || word.width < 0.0
        || word.height < 0.0
    {
        return Err(CropError::InvalidGeometry(
            "word coordinates must be finite and sizes must be non-negative".to_owned(),
        ));
    }

    let side = (4.0 * word.width)
        .max(10.0 * word.height)
        .max(MINIMUM_WORD_CROP_SIDE)
        .ceil()
        .min(frame_width.min(frame_height) as f64) as u32;
    let side = side.max(1);
    let center_x = word.x + word.width / 2.0;
    let center_y = word.y + word.height / 2.0;
    let maximum_x = frame_width - side;
    let maximum_y = frame_height - side;
    let x = (center_x - f64::from(side) / 2.0)
        .floor()
        .clamp(0.0, f64::from(maximum_x)) as u32;
    let y = (center_y - f64::from(side) / 2.0)
        .floor()
        .clamp(0.0, f64::from(maximum_y)) as u32;

    Ok(PixelRect {
        x,
        y,
        width: side,
        height: side,
    })
}
