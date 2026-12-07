# Angular Animation Patterns (`angular-animations`)

Reference patterns for Angular v22+ native DOM transitions, CSS `@starting-style`, state transitions, and third-party JS animation integration.

## Native Enter & Leave (`animate.enter` / `animate.leave`)

Use `animate.enter="css-class"`, `animate.leave="css-class"`, or CSS `@starting-style`. Angular waits for CSS transitions/animations before removing DOM nodes on leave.

## Third-Party JS Libraries (GSAP / Web Animations API)

Bind `(animate.leave)="onLeave($event)"` with `AnimationCallbackEvent` and invoke `event.animationComplete()` on finish so Angular does not wait for the 4-second `MAX_ANIMATION_TIMEOUT`. Always honor `(prefers-reduced-motion: reduce)` in CSS and JS callbacks.

## State & Auto-Height Transitions

- Toggle classes from a signal (`[class.open]="isOpen()"`) and animate with CSS `transition`.
- Auto-height accordion panels: wrap inner content with `display: grid; grid-template-rows: 0fr` transitioning to `1fr`.
- Staggered lists: compute per-item `style.animation-delay` from `@for`'s `$index`.

## Legacy Package Migration

When refactoring legacy code from the deprecated animation package, query Context7 Angular docs ("Migrating away from Angular's Animations package") for exact provider removal and directive replacements, preferring native CSS keyframes and `animate.enter`/`animate.leave`.
