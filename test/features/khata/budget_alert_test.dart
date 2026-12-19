import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/features/khata/background/budget_check.dart';

void main() {
  BudgetAlert a(double budget, double total, double added) => budgetAlertFor(budget: budget, total: total, added: added);

  test('no budget set means no alert', () {
    expect(a(0, 9000, 9000), BudgetAlert.none);
  });

  test('a single 6,000 expense on a 6,000 budget counts as exceeded', () {
    expect(a(6000, 6000, 6000), BudgetAlert.exceeded);
  });

  test('going over the budget by a little fires exceeded', () {
    expect(a(6000, 6100, 1100), BudgetAlert.exceeded);
  });

  test('jumping from nothing to far above the budget fires exceeded (not the 80% warning)', () {
    expect(a(6000, 9000, 9000), BudgetAlert.exceeded);
  });

  test('crossing 80% fires the warning', () {
    expect(a(6000, 4900, 900), BudgetAlert.warn80);
    expect(a(6000, 4800, 4800), BudgetAlert.warn80, reason: 'exactly 80%');
  });

  test('staying under 80% is silent', () {
    expect(a(6000, 4700, 700), BudgetAlert.none);
  });

  test('between 80% and 100% after already being above 80% is silent', () {
    expect(a(6000, 5500, 200), BudgetAlert.none);
  });

  test('adding to a category that is already over budget reminds the user', () {
    expect(a(6000, 7000, 500), BudgetAlert.stillOver);
  });

  test('a zero or negative amount never alerts', () {
    expect(a(6000, 7000, 0), BudgetAlert.none);
    expect(a(6000, 7000, -5), BudgetAlert.none);
  });
}
