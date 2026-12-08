//! Host (native-guest) bindings for a WIT `async func` are sync (#790).
//!
//! `greet` is declared `async func` in wit_async/hello_async.wit. The
//! native-guest wit-bindgen run passes `--async=-all`, so the host crate has a
//! sync `Guest::greet` that host code can implement and call. Before #790 the
//! crate was generated empty (#720), and this file did not compile.

use hello_p3_asyncfn_bindings::exports::hello::asyncfn::greeting::Guest;

struct Greeter;

impl Guest for Greeter {
    fn greet(name: String) -> String {
        format!("Hello, {name}")
    }
}

#[test]
fn async_func_host_binding_is_sync() {
    assert_eq!(<Greeter as Guest>::greet("host".to_string()), "Hello, host");
}
