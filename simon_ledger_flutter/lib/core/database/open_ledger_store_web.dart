import 'package:sembast_web/sembast_web.dart';

Future<Database> openLedgerStore() =>
    databaseFactoryWeb.openDatabase('simon-ledger-v3');
