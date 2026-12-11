//! no_std component with an async export (#796, the wohl#141 shape).
#![no_std]

extern crate alloc;

use alloc::format;
use alloc::string::String;
use greet_no_std_async_bindings::exports::nostd::greet_async::greeting::Guest;

include!("../alloc_panic.rs");

struct Component;

impl Guest for Component {
    async fn greet(name: String) -> String {
        format!("Hello, {}!", name)
    }
}

greet_no_std_async_bindings::export!(Component with_types_in greet_no_std_async_bindings);
