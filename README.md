# منصة إدارة سام للطاقة - Sam Energy (Flutter)

## الهوية البصرية وأيقونة المنصة
1. ضع صورة شعار سام انرجي المرفقة في المسار:
   `assets/images/sam_energy_logo.png`
2. انسخ الحزم والإعدادات من `pubspec_dependencies.yaml` إلى `pubspec.yaml` ثم نفّذ:
   ```bash
   flutter pub get
   dart run flutter_launcher_icons
   ```
   سيقوم هذا بتعيين شعار **Sam Energy** كأيقونة للتطبيق على أندرويد وiOS، وعرضه في الشريط العلوي (`AppBar`) مع ألوان الهوية (الأخضر الداكن `#1B5E20`، الذهبي الشمسي `#D4A017`، والكحلي الداكن `#102A36`).

## هيكل الملفات المرفقة
- `lib/theme/sam_energy_theme.dart`: ألوان وسمة منصة سام انرجي.
- `lib/widgets/sam_brand_logo.dart`: ودجت الشعار والعنوان للشريط العلوي.
- `lib/models/`: نماذج البيانات (`AdminUserModel`, `StoreModel`, `OrderModel`, `ProjectStudyModel`).
- `lib/services/excel_export_service.dart`: تصدير التقارير إلى Excel (`.xlsx`).
- `lib/repositories/`: طبقة SQLite المحلية والنسخ الاحتياطي والاستعادة.
- `lib/controllers/app_workspace_controller.dart`: المتحكم المركزي (`ChangeNotifier`).
- `lib/screens/` و `lib/widgets/`: لوحة تحكم الأدمن، شاشة تفاصيل الدراسة، فحص تكرار الطلب المعلق، ونافذة تفاصيل الطلب وتعديل حالته.
