import 'package:flutter/foundation.dart';
import '../services/bootstrap_service.dart';

class BootstrapDebugController extends ChangeNotifier {
  bool isLoading = false;
  BootstrapResult? lastResult;
  List<dynamic> users = const [];
  List<dynamic> stores = const [];
  List<dynamic> orders = const [];
  List<dynamic> studies = const [];

  Future<BootstrapResult> loadWorkspace(String token) async {
    isLoading = true;
    notifyListeners();

    final result = await BootstrapService.fetchBootstrap(token);
    lastResult = result;

    if (result.isOk) {
      users = result.users;
      stores = result.stores;
      orders = result.orders;
      studies = result.studies;
    }

    isLoading = false;
    notifyListeners();
    return result;
  }
}
