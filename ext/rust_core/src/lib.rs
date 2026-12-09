use magnus::{function, prelude::*, Error, Ruby};
use rayon::prelude::*;

fn parallel_sum_of_squares(numbers: Vec<i64>) -> i64 {
    numbers.par_iter().map(|&n| n * n).sum()
}

fn health_check(name: String) -> String {
    format!("RustCore aktif! Merhaba, {name}.")
}

#[magnus::init]
fn init(ruby: &Ruby) -> Result<(), Error> {
    let module = ruby.define_module("RustCore")?;
    module.define_singleton_method("health_check", function!(health_check, 1))?;
    module.define_singleton_method(
        "parallel_sum_of_squares",
        function!(parallel_sum_of_squares, 1),
    )?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn computes_parallel_sum_of_squares() {
        assert_eq!(parallel_sum_of_squares(vec![1, 2, 3, 4]), 30);
    }
}
