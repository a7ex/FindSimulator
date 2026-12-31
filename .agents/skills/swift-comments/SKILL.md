---
name: swift-comments
description: Write or review DocC and implementation comments for new Swift code, maintain comments affected by changes, and document existing code on request.
---

# Swift comments

## Scope

Apply these rules to **new code**, including new declarations in existing files. Refactor existing code or retrofit its comments only when explicitly asked.

Keep comments accurate when an authorized change affects the behavior they describe. The possibility that a comment might go stale is no reason to omit useful guidance.

## Decide when to use DocC

Check the target containing the declaration and its effective access level, including implicit `internal` access. Use `///` for DocC.

- **Public types, functions and variables** require DocC in every target.
- **Internal types, functions and variables** require DocC in app targets. In all other targets, including frameworks and packages, DocC is optional. Add it where it helps callers understand the API.
- **Private declarations**, including methods and properties, stay out of DocC. Use regular comments (`//`) when an explanation helps.

Use `//` to explain why a workaround, hack or otherwise hard-to-follow piece of code is necessary. Skip comments that merely repeat obvious code.

## Write the summary

Begin with a short summary ending in a period. Follow the [Swift API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/).

- Describe what a type or property **is**. Explain the purpose or role of each documented class or struct. For a Boolean, explain what `true` means.
- Describe what a function **does**, an initializer **creates**, or a subscript **accesses**.
- Add a separate paragraph only when callers need more context, such as side effects or interactions between options.

## Apply this project's conventions

Place the DocC comment immediately above the declaration. After the summary or discussion, leave a blank `///` line before the [DocC fields](https://developer.apple.com/documentation/xcode/writing-symbol-documentation-in-your-source-files).

1. Write one `- Parameter name:` entry per parameter in declaration order. Use the local name, even when the argument label differs. Explain meaningful defaults, units or accepted values.
2. For throwing APIs, use `- Throws:` to explain when the call can fail.
3. End with `- Returns:` for a returned value. Explain meaningful empty or `nil` results. Omit this field for `Void` and initializers.

### Example for an internal type in an app target

```swift
/// Interface to the simctl and xcrun command-line tools.
struct SimulatorControl {
    /// Returns matching simulators grouped by runtime.
    ///
    /// - Parameter bootState: Use `"booted"` or `"shutdown"` to restrict the results.
    ///   The default `"all"` includes every state.
    /// - Throws: If the simulator list or required SDK version cannot be read or parsed.
    /// - Returns: One `OsVersion` per matching runtime, or an empty array if no device matches.
    func filterSimulators(bootState: String = "all") throws -> [OsVersion] { /* … */ }
}
```

Check the comment against the signature, implementation and tests. If they disagree, flag the discrepancy before changing the documented contract. The comment may describe intended behavior that the code fails to implement.
