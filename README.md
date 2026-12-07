# LotiqLabIcons

[LotiqLab animated icons](https://lotiqlab.com/animated-icons) for SwiftUI: 1,161 icons that move.
- Outline, solid or duotone, at any weight, in any color.
- Built in: no Lottie runtime, no dependencies.
- Runs on iOS 15+, macOS 12+, tvOS 15+, watchOS 8+ and visionOS.

## Install

1. **Add the package.** In Xcode, go to File › Add Package Dependencies and paste
   `https://github.com/its-harsshhh/LotiqLab-icons-swift`.
2. **Add the icons you use.** In your project folder, run:

   ```bash
   npx lotiqlab add bell check
   ```

   That writes `bell.lqi` and `check.lqi` into a `LotiqLabIcons` folder. Drag that folder into your app target once, choosing **Create folder references**. Icons you add later show up on their own.

## Use

```swift
import SwiftUI
import LotiqLabIcons

LotiqLabIcon("bell")                                   // plays on tap and hover
    .frame(width: 24, height: 24)

LotiqLabIcon("bell", style: .duotone, weight: 1.5, motion: .strong)
    .foregroundStyle(.orange)

@State var done = false
LotiqLabIcon("check", isOn: $done)                     // two states: switches when `done` changes
```

| Parameter | Default | |
|---|---|---|
| `style` | `.outline` | `.outline`, `.solid` or `.duotone`. |
| `weight` | `2` | Outline weight, from 1 to 3. |
| `motion` | `.light` | `.light` is short and quiet. `.strong` is bigger. |
| `trigger` | `.auto` | Two-state icons follow `isOn` (or switch on tap), loaders loop, and every other icon plays on tap and hover. You can also set `.hover`, `.tap`, `.loop`, `.once` or `.none`. |
| `isOn` | | Two-state icons only. `true` shows the end state. |
| `label` | the icon's name | The VoiceOver label. |
| `controller` | | Pass a `LotiqLabIconController` and call `play()` from your code. |

- **Color** comes from `.foregroundStyle`.
- **Size** comes from `.frame`, and the icon stays square.
- **Reduce Motion:** when it's on, icons don't play on their own.
- **Taps:** the icon never takes a tap from a `Button` around it.

## Files

Each `.lqi` file holds the icon's motions in every look. The format is documented in `FORMAT.md`. To load a file yourself, use
`LotiqLabIcon(document: try LqiDocument(data: data))`.

## License

MIT. See `LICENSE`.
