use super::*;

#[test]
fn word_crop_uses_the_260_pixel_minimum_and_clamps_to_the_frame_origin() {
    let crop =
        word_crop_rect(rect(20.0, 30.0, 30.0, 10.0), 1_000, 800).expect("calculate word crop");

    assert_eq!(
        crop,
        PixelRect {
            x: 0,
            y: 0,
            width: 260,
            height: 260
        }
    );
}

#[test]
fn word_crop_centers_the_square_around_the_word() {
    let crop =
        word_crop_rect(rect(400.0, 300.0, 40.0, 20.0), 1_000, 800).expect("calculate word crop");

    assert_eq!(
        crop,
        PixelRect {
            x: 290,
            y: 180,
            width: 260,
            height: 260
        }
    );
}

#[test]
fn word_crop_uses_four_word_widths_when_that_is_larger() {
    let crop =
        word_crop_rect(rect(400.0, 300.0, 100.0, 10.0), 1_000, 800).expect("calculate word crop");

    assert_eq!(
        crop,
        PixelRect {
            x: 250,
            y: 105,
            width: 400,
            height: 400
        }
    );
}

#[test]
fn word_crop_uses_ten_word_heights_when_that_is_larger() {
    let crop =
        word_crop_rect(rect(400.0, 300.0, 20.0, 40.0), 1_000, 800).expect("calculate word crop");

    assert_eq!(
        crop,
        PixelRect {
            x: 210,
            y: 120,
            width: 400,
            height: 400
        }
    );
}

#[test]
fn word_crop_clamps_to_the_far_frame_edges() {
    let crop =
        word_crop_rect(rect(900.0, 700.0, 40.0, 20.0), 1_000, 800).expect("calculate word crop");

    assert_eq!(
        crop,
        PixelRect {
            x: 740,
            y: 540,
            width: 260,
            height: 260
        }
    );
}

#[test]
fn word_crop_shrinks_to_fit_a_small_frame() {
    let crop = word_crop_rect(rect(20.0, 20.0, 30.0, 10.0), 120, 100).expect("calculate word crop");

    assert_eq!(
        crop,
        PixelRect {
            x: 0,
            y: 0,
            width: 100,
            height: 100
        }
    );
}

#[test]
fn word_crop_rejects_empty_frames_and_invalid_word_geometry() {
    assert!(word_crop_rect(rect(0.0, 0.0, 10.0, 10.0), 0, 100).is_err());
    assert!(word_crop_rect(rect(0.0, 0.0, -1.0, 10.0), 100, 100).is_err());
    assert!(word_crop_rect(rect(f64::NAN, 0.0, 10.0, 10.0), 100, 100).is_err());
}

fn rect(x: f64, y: f64, width: f64, height: f64) -> ImageRect {
    ImageRect {
        x,
        y,
        width,
        height,
    }
}
