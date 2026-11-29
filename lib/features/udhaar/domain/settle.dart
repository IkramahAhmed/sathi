/// The entry that brings a balance to zero, or null when it is already zero.
///
/// A balance owed to you (positive) is paid back, so it is a `received` entry.
/// A balance you owe (negative) is paid, so it is a `gave` entry. Older entries
/// are never touched.
({String type, double amount})? settlementFor(double balance) {
  if (balance == 0) return null;
  return (type: balance > 0 ? 'received' : 'gave', amount: balance.abs());
}
