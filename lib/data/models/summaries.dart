/// Format a [DateTime] as an ISO-8601 string that always includes an explicit timezone offset (`Z` or `±HH:MM`).
String formatIsoWithTimeZone(DateTime value) {
  if (value.isUtc) return value.toIso8601String();
  final offset = value.timeZoneOffset;
  final sign = offset.isNegative ? '-' : '+';
  final totalMinutes = offset.inMinutes.abs();
  final hours = (totalMinutes ~/ 60).toString().padLeft(2, '0');
  final mins = (totalMinutes % 60).toString().padLeft(2, '0');
  return '${value.toIso8601String()}$sign$hours:$mins';
}

/// Preserve decimal cents when adding ordinary monetary amounts.
double addMoney(double left,double right) {
  final a = left * 100, b = right * 100;
  if (a.isFinite && b.isFinite && (a-a.round()).abs()<1e-8 && (b-b.round()).abs()<1e-8) {
    return (a.round()+b.round())/100;
  }
  return left+right;
}

class DailySummary {
  DailySummary({required DateTime date, this.foodExpense = 0, this.otherExpense = 0,
    this.totalIncome = 0, this.transactionCount = 0}): date = DateTime(date.year,date.month,date.day);
  final DateTime date;
  final double foodExpense, otherExpense, totalIncome;
  final int transactionCount;
  double get totalExpense => addMoney(foodExpense, otherExpense);
}

class MonthlySummary {
  MonthlySummary({required this.year,required this.month,this.foodExpense=0,this.otherExpense=0,
    this.totalIncome=0,this.transactionCount=0,Map<int,double> dailyTotals=const {}}):
    dailyTotals=Map.unmodifiable(dailyTotals);
  final int year, month, transactionCount;
  final double foodExpense,otherExpense,totalIncome;
  final Map<int,double> dailyTotals;
  double get totalExpense => addMoney(foodExpense, otherExpense);
  double get maxDailyExpense => dailyTotals.values.fold(0.0,(largest,v)=>v>largest?v:largest);
}
