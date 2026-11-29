import 'package:warehouse_project/core/supabase_config.dart';
import 'package:warehouse_project/models/wms_models.dart';

/// Mengambil SEMUA barang aktif. Supabase membatasi 1000 baris per request,
/// jadi data diambil bertahap agar valuasi & hitungan tidak terpotong.
Future<List<ItemModel>> fetchAllActiveItems() async {
  const page = 1000;
  final out = <ItemModel>[];
  var from = 0;
  while (true) {
    final res = await supabase
        .from('items')
        .select('*, categories(name)')
        .eq('is_active', true)
        .order('name', ascending: true)
        .order('id', ascending: true)
        .range(from, from + page - 1);
    final list = (res as List<dynamic>)
        .map((e) => ItemModel.fromJson(e as Map<String, dynamic>))
        .toList();
    out.addAll(list);
    if (list.length < page) break;
    from += page;
  }
  return out;
}
