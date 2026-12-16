/// Formato de importes de la app (dos decimales).
///
/// Se mantiene simple y sin dependencias: el backend entrega los precios como
/// número decimal.
String formatAmount(double value) => '\$${value.toStringAsFixed(2)}';
