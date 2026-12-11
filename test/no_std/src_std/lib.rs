//! Planted control for no_imports_test (#796): the same component with std,
//! whose wasip2 runtime imports wasi:* interfaces.
use greet_std_bindings::exports::nostd::greet::greeting::Guest;

struct Component;

impl Guest for Component {
    fn greet(name: String) -> String {
        format!("Hello, {}!", name)
    }
}

greet_std_bindings::export!(Component with_types_in greet_std_bindings);
