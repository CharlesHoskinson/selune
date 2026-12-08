///|
/// Shared Audio QA constants, dB conversion helpers, and result DTOs (`WM-024`).

///|
pub const FLOOR_DB : Double = -160.0

///|
pub const DC_OFFSET_LIMIT : Double = 0.01

///|
pub const SHOWCASE_CEILING_DBFS : Double = -0.5

///|
pub const SHOWCASE_MIN_RMS_DBFS : Double = -30.0

///|
pub const SHOWCASE_MAX_RMS_DBFS : Double = -6.0

///|
/// Converts a linear amplitude (`>= 0`) to decibels relative to full scale (`dBFS`),
/// clamping near-zero values to `FLOOR_DB` (`-160.0 dBFS`).
pub fn amp_to_dbfs(amp : Double) -> Double {
  if amp.is_nan() || amp.is_inf() {
    return FLOOR_DB
  }
  let mag = amp.abs()
  if mag <= 1.0e-8 {
    FLOOR_DB
  } else {
    20.0 * @math.log10(mag)
  }
}

///|
/// Converts a linear power ratio `num / den` to decibels, clamping tiny ratios to `FLOOR_DB`.
pub fn power_ratio_to_db(num : Double, den : Double) -> Double {
  if den <= 1.0e-20 || num <= 0.0 || num.is_nan() || den.is_nan() {
    FLOOR_DB
  } else {
    let ratio = num / den
    if ratio <= 1.0e-16 {
      FLOOR_DB
    } else {
      10.0 * @math.log10(ratio)
    }
  }
}

///|
/// Spectral distortion and aliasing measurement emitted by `measure_thd_and_aliasing_db`.
#derive(Debug, Eq)
pub(all) struct ThdAliasingReport {
  fundamental_hz : Double
  fundamental_db : Double
  thd_db : Double
  aliasing_db : Double
  thd_plus_noise_db : Double
}

///|
/// Structured verdict emitted by `evaluate_stereo_qa` and `evaluate_showcase_qa` (`WM-024`).
/// `verdict` uses only the exact Selune 10-value evidence vocabulary (`"passed"` or `"failed"`).
#derive(Debug, Eq)
pub(all) struct AudioQaReport {
  verdict : String
  non_finite_count : Int32
  sample_peak : Double
  sample_peak_dbfs : Double
  true_peak : Double
  true_peak_dbtp : Double
  dc_offset_left : Double
  dc_offset_right : Double
  max_dc_offset : Double
  rms_dbfs : Double
  spectral_centroid_hz : Double
  defects : Array[String]
}
