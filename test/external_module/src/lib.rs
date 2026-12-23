use greeter_bindings::exports::external::greeting::greeting::{Guest, Style};

struct Component;

impl Guest for Component {
    fn greet(name: String, style: Style) -> String {
        let greeting = if style.contains(Style::POLITE) {
            format!("Good day, {name}")
        } else {
            format!("Hello, {name}")
        };
        if style.contains(Style::LOUD) {
            greeting.to_uppercase()
        } else {
            greeting
        }
    }
}

greeter_bindings::export!(Component with_types_in greeter_bindings);
