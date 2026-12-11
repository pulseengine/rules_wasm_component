//! no_std component (#796): links neither std nor its wasip2 runtime.
#![no_std]

extern crate alloc;

use alloc::format;
use alloc::string::String;
use greet_no_std_bindings::exports::nostd::greet::greeting::Guest;

include!("../alloc_panic.rs");

struct Component;

impl Guest for Component {
    fn greet(name: String) -> String {
        format!("Hello, {}!", name)
    }
}

greet_no_std_bindings::export!(Component with_types_in greet_no_std_bindings);
