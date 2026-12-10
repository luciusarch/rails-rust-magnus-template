use std::{env, fs, hint::black_box, time::Instant};

use rust_core::compute::{parallel_sum_of_squares, serial_sum_of_squares};

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let args: Vec<_> = env::args().skip(1).collect();
    let [mode, path, count, expected, warmups, samples] = args.as_slice() else {
        return Err("expected mode, fixture, count, oracle, warmup count, sample count".into());
    };
    let bytes = fs::read(path)?;
    let count = count.parse::<usize>()?;
    if count.checked_mul(8) != Some(bytes.len()) {
        return Err("fixture length mismatch".into());
    }
    let values: Vec<i64> = bytes
        .chunks_exact(8)
        .map(|chunk| i64::from_le_bytes(chunk.try_into().unwrap()))
        .collect();
    let (kernel, threads) = match mode.as_str() {
        "rust_serial" => (
            serial_sum_of_squares as fn(&[i64]) -> Result<i64, rust_core::error::ComputeError>,
            1,
        ),
        "rust_rayon" => (
            parallel_sum_of_squares as fn(&[i64]) -> Result<i64, rust_core::error::ComputeError>,
            rayon::current_num_threads(),
        ),
        _ => return Err("unknown Rust kernel".into()),
    };

    let warmups = warmups.parse::<usize>()?;
    let samples = samples.parse::<usize>()?;
    let expected = expected.parse::<i64>()?;
    if let Ok(seconds) = env::var("RR003_PROFILE_SECONDS") {
        let start = Instant::now();
        let limit = std::time::Duration::from_secs(seconds.parse()?);
        let mut operations = 0;
        while start.elapsed() < limit {
            if black_box(kernel(black_box(&values)))? != expected {
                return Err("result differs from oracle".into());
            }
            operations += 1;
        }
        println!(
            "{{\"result\":\"{}\",\"operations\":{},\"effective_threads\":{}}}",
            expected, operations, threads
        );
        return Ok(());
    }
    let mut durations = Vec::with_capacity(warmups + samples);
    for _ in 0..warmups + samples {
        let start = Instant::now();
        let result = black_box(kernel(black_box(&values)));
        let duration = start.elapsed().as_nanos();
        if result? != expected {
            return Err("result differs from oracle".into());
        }
        durations.push(duration);
    }
    println!(
        "{{\"warmup_ns\":{:?},\"samples_ns\":{:?},\"result\":\"{}\",\"effective_threads\":{},\"worker_verification\":\"rayon-api-or-serial\",\"group_wall_ns\":null,\"gc\":null}}",
        &durations[..warmups], &durations[warmups..], expected, threads
    );
    Ok(())
}
