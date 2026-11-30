---
inclusion: manual
---
## 1. Stack
React Native (New Architecture) · Uniwind (Tailwind) + `StyleSheet` (§2) · HeroUI Native · React Navigation Static API · FlashList · Reanimated · react-native-haptic-feedback · AsyncStorage (non-sensitive Query cache) · react-native-keychain (secrets, §7). Shared React stack: frontend §1.

## 2. Styling — two systems
### 2.1
`className` (Uniwind) for static presentation: typography, colour, spacing, layout, borders, tokens. `<Text className="text-sm text-muted">`.
### 2.2
`StyleSheet.create()` for dynamic/computed values, complex containers, absolute/pixel layout; platform shadows only if `shadow-*` via `className` fails on Android (RN conversion: `DESIGN.md` § Elevation & Depth).
### 2.3
One system per element: ✅ `<View className="bg-surface p-4" />` · ✅ `<View style={s.card} />` · ❌ `<View className="bg-surface" style={{ padding: 16 }} />`. Exception: dynamic value on a StyleSheet base `style={[s.bar, { width: `${progress}%` }]}`. Never silently convert a screen between `className` and `StyleSheet` (refactor decision).
### 2.4
Tokens in `global.css`; `DESIGN.md` explains them; `pnpm design:check` keeps them in step. First that fits:
```
static presentation           className                     bg-surface text-label-sm rounded-3xl shadow-md
colour on a native colour prop *ClassName + accent-          colorClassName, tintColorClassName
colour in JS (SVG, gradient)  useTokenColor('text-…')       takes a utility class; colour | undefined
non-colour (radius, alpha)    useToken('--…')               takes a variable (`--${string}`); numbers on native
```
`@theme static` tokens only via `useToken` (no `--color-` prefix → no utility class, e.g. no `bg-scrim-*`).
### 2.5
StyleSheet named `s`, file bottom (universal §4.1 slot 10), keys A–Z (nested too), named for what they style (`s.avatar`; wrappers `s.card` `s.row` `s.header`).
### 2.6
Every theme declares the same variable set (Uniwind reports a mismatch without failing the build; token silently misresolves). New name → `@theme`, never one theme block.
### 2.7
`react-native-svg` masks alpha off `stopColor`: store gradient stops as hex + number (`stopOpacity`), recombine at the call site. Gradient stops only; `stroke`/`fill`/CSS honour `rgba()`.

## 3. Navigation
### 3.1
`[Domain]StackNavigator.tsx` → `export const [Domain]Stack` (tabs `[Domain]Tabs`). Route keys PascalCase without `Screen` (`EditProfileScreen` → `EditProfile`), A–Z. Collision → prefix the flow-scoped one with its flow: `OnboardingProfileSetupScreen` / `OnboardingProfileSetup`.
### 3.2
`RootParamList` via `StaticParamList<typeof RootStack>`. Never `useNavigation<any>()`.
### 3.3
Every screen's root is `<Screen>` (SafeArea, status bar, header, scroll/keyboard, padding, loading); customize via props (`headerTitle`, `headerRight`, `scroll={false}`), never a hand-rolled header.

## 4. Press feedback
Every tappable element shows visible feedback; no dead tap targets.
```
labelled button                         library Button
card, row, icon button, tappable box    PressableFeedback (scale + haptics)
low-level press inside a control        bare Pressable
```
- Never `TouchableOpacity`. Haptics on by default; `haptic={false}` disables. Bare `Pressable` calls the haptics helper manually, styles via `style={({ pressed }) => [s.button, pressed && { opacity: 0.85 }]}`.

## 5. Lists, images, memory
- `FlashList` for long/unbounded lists (universal §1.2 rule 3); `FlatList` only short/heterogeneous. Give the sizing hints its version asks for.
- Rows light, `React.memo`, no per-row effects/async. `keyExtractor` = `item.id`.
- `showsHorizontalScrollIndicator={false}` / `showsVerticalScrollIndicator={false}` on every `ScrollView`/`FlatList`/`FlashList` (frontend §3.5).
- Remote images via the project's caching image component, at display size.
- Clean up every listener/timer/subscription (`AppState`, `NetInfo`, navigation, native emitters); cancel/ignore async after unmount.

## 6. Offline
- Query cache persisted to AsyncStorage.
- Connectivity only via `onlineManager` (fed by NetInfo); no parallel listeners.
- `useRefreshOnFocus` per screen + `AppState` foreground refetch from bootstrap. Never remove these or the persister.

## 7. Secure storage
- Tokens, credentials, PII → OS secure store (Keychain/Keystore), never AsyncStorage.
- Persister excludes PII-laden queries.
- No secrets in the bundle or bundled `.env`; only non-secret endpoints/flags.
- Amplify stores Cognito tokens in the secure store, not its default unencrypted storage.
- Clear secure storage on logout.

## 8. Accessibility
`accessibilityRole` on every interactive element · `accessibilityLabel` for icon-only · `hitSlop` to ~44–48 px · `accessible={false}` on decorative media · never disable font scaling (Dynamic Type) on primary content.

## 9. Native — approval required
Suggest the command; never run `pod install`/`gradle` or a native rebuild.
- iOS: `Info.plist`, `Podfile`, `AppDelegate.*`, `.xcodeproj`/`.xcworkspace`.
- Android: `build.gradle`, `AndroidManifest.xml`, Kotlin/Java.
- Build config: `babel.config.js`, `metro.config.js`, `tsconfig.json` aliases, Tailwind config.
- Native-module installs (pods/gradle/autolinking): suggest the `pnpm add`.
- Major bumps of React Native, React, React Navigation.

## 10. Agent directives
- Editing UI: note iOS/Android differences (shadows, safe areas, status bar, text baseline).
