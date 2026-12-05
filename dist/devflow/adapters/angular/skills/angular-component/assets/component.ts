import { Component, computed, input, output } from '@angular/core';

@Component({
  selector: 'app-__name__',
  template: `
    <section class="__name__">
      <h2>{{ title() }}</h2>
      <p>{{ summary() }}</p>
      <button type="button" (click)="selected.emit(title())">Select</button>
    </section>
  `,
  host: {
    class: 'block',
  },
})
export class __Name__Component {
  readonly title = input.required<string>();
  readonly count = input(0);
  readonly selected = output<string>();

  protected readonly summary = computed(() => `${this.title()} (${this.count()})`);
}
