import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:nilesoft_erp/layers/domain/models/invoice_model.dart';
import 'package:nilesoft_erp/layers/domain/models/items_model.dart';
import 'package:nilesoft_erp/layers/domain/models/mobile_item_units_model.dart';
import 'package:nilesoft_erp/layers/domain/models/settings_model.dart';
import 'package:nilesoft_erp/layers/data/local/database_constants.dart';
import 'package:nilesoft_erp/layers/data/repositories/local_repositories/mobile_item_units_repo_impl.dart';
import 'package:nilesoft_erp/layers/data/repositories/local_repositories/settings_repo_impl.dart';
import 'package:nilesoft_erp/layers/presentation/components/custom_textfield.dart';
import 'package:nilesoft_erp/layers/presentation/components/dropdown/items_dropdown.dart';
import 'package:nilesoft_erp/layers/presentation/components/dropdown/units_dropdown.dart';
import 'package:nilesoft_erp/layers/presentation/components/rect_button.dart';
import 'package:nilesoft_erp/layers/presentation/pages/Resales/bloc/resales_state.dart';
import 'package:nilesoft_erp/layers/presentation/pages/Resales/bloc/resales_event.dart';

import '../bloc/resales_bloc.dart';

final priceControlleer = TextEditingController();

/// Price of one [unitFactor] unit, given [itemPrice] quoted for the item's own
/// unit whose factor is [itemUnitFactor]. Factors are relative to one common base.
double unitPriceFromItemPrice({
  required double itemPrice,
  required double itemUnitFactor,
  required double unitFactor,
}) {
  final double own = itemUnitFactor > 0 ? itemUnitFactor : 1.0;
  return itemPrice / own * unitFactor;
}
final disControlleer = TextEditingController();
final disRatioControlleer = TextEditingController();
final taxControlleer = TextEditingController();
final qtyControlleer = TextEditingController();
List<ItemsModel> myItems = [];
ItemsModel? selectedItem;
int idx = 0;

class AddnewPopup extends StatefulWidget {
  const AddnewPopup(
      {super.key,
      required this.isEdit,
      this.toEdit,
      required this.allDtl,
      required this.id,
      required this.headid,
      this.customerAccId});
  final bool isEdit;
  final SalesDtlModel? toEdit;
  final int id;
  final int headid;
  final List<SalesDtlModel> allDtl;
  /// Current resale customer id (same as invoice [accid]); used for last sale price.
  final String? customerAccId;

  @override
  State<AddnewPopup> createState() => _AddnewPopupState();
}

class _AddnewPopupState extends State<AddnewPopup> {
  List<MobileItemUnitsModel> itemUnits = [];
  MobileItemUnitsModel? selectedUnit;
  bool isMultiUnitEnabled = false;
  bool _editStateHandled = false; // Track if ReEditState has been handled

  @override
  void initState() {
    super.initState();
    // Load settings when popup opens
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadSettings();
    });
  }

  Future<void> _loadSettings() async {
    SettingsRepoImpl settingsRepo = SettingsRepoImpl();
    List<SettingsModel> settings = await settingsRepo.getSettings(
        tableName: DatabaseConstants.settingsTable);
    if (mounted) {
      setState(() {
        if (settings.isNotEmpty) {
          isMultiUnitEnabled = settings[0].multiunit == true;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<ResalesBloc>();
    double width = MediaQuery.sizeOf(context).width;

    return PopScope(
      // ignore: deprecated_member_use
      onPopInvoked: (popped) {
        _resetControllers();
      },
      child: SizedBox(
        width: 450,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          contentPadding: const EdgeInsets.all(20),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 20),
              // Dropdown for "اختر العميل"
              Directionality(
                textDirection: TextDirection.rtl,
                child: BlocConsumer<ResalesBloc, ResalesState>(
                  listener: (context, state) =>
                      _handleStateChange(state, context),
                  builder: (context, state) {
                    return _buildDropdown(state, bloc, context);
                  },
                ),
              ),
              const SizedBox(height: 12),
              // TextFields for price, discount, quantity
              _buildTextFields(bloc),
              const SizedBox(height: 20),
              // Footer Buttons
              _buildFooterButtons(context, width, bloc),
            ],
          ),
        ),
      ),
    );
  }

  void _resetControllers() {
    priceControlleer.clear();
    disControlleer.clear();
    disRatioControlleer.clear();
    taxControlleer.clear();
    qtyControlleer.clear();
    selectedItem = null;
    myItems = [];
    _editStateHandled = false; // Reset the flag when resetting
    setState(() {
      itemUnits = [];
      selectedUnit = null;
    });
  }

  Future<void> _loadSettingsAndUnits() async {
    if (!mounted || selectedItem == null || selectedItem!.itemid == null) {
      if (mounted) {
        setState(() {
          itemUnits = [];
          selectedUnit = null;
        });
      }
      return;
    }

    // Store itemid in a local variable to avoid null check issues
    final itemId = selectedItem?.itemid;
    if (itemId == null) {
      if (mounted) {
        setState(() {
          itemUnits = [];
          selectedUnit = null;
        });
      }
      return;
    }

    SettingsRepoImpl settingsRepo = SettingsRepoImpl();
    List<SettingsModel> settings = await settingsRepo.getSettings(
        tableName: DatabaseConstants.settingsTable);

    bool multiUnitEnabled = false;
    if (settings.isNotEmpty) {
      multiUnitEnabled = settings[0].multiunit == true;
    }

    MobileItemUnitsRepoImpl unitsRepo = MobileItemUnitsRepoImpl();
    List<MobileItemUnitsModel> loadedUnits =
        await unitsRepo.getMobileItemUnitsByItemId(
            itemId: itemId, tableName: DatabaseConstants.mobileItemUnitsTable);

    // Always add the basic unit from the items table if it exists
    if (selectedItem!.unitid != null || selectedItem!.unitname != null) {
      // Create a unit from the item's unit information (basic unit)
      MobileItemUnitsModel itemUnit = MobileItemUnitsModel(
        itemid: selectedItem!.itemid,
        unitid: selectedItem!.unitid,
        unitname: selectedItem!.unitname,
        factor: selectedItem!.factor ??
            1.0, // Default factor to 1.0 if not provided
      );

      // Check if this unit already exists in loadedUnits (to avoid duplicates)
      bool unitExists = loadedUnits
          .any((unit) => unit.unitid == itemUnit.unitid && unit.unitid != null);

      // If not found, add the basic unit from items table
      if (!unitExists) {
        loadedUnits.insert(
            0, itemUnit); // Insert at the beginning as the basic unit
      }
    }

    if (mounted) {
      setState(() {
        isMultiUnitEnabled = multiUnitEnabled;
        itemUnits = loadedUnits;
        // Default to the item's own unit: that is the unit its price is for
        // (ticket 7079). Fall back to the first unit.
        if (itemUnits.isNotEmpty && selectedUnit == null) {
          selectedUnit = itemUnits.firstWhere(
            (unit) =>
                unit.unitid != null && unit.unitid == selectedItem!.unitid,
            orElse: () => itemUnits[0],
          );
          _updatePriceWithFactor();
        }
      });
    }
  }

  /// Factor of the item's own unit (the unit [ItemsModel.price] is quoted in).
  /// Prefers the units table entry for that unit, then the item row, then 1.
  double _itemUnitFactor() {
    final String? ownUnitId = selectedItem?.unitid;
    if (ownUnitId != null) {
      for (final unit in itemUnits) {
        if (unit.unitid == ownUnitId && (unit.factor ?? 0) > 0) {
          return unit.factor!;
        }
      }
    }
    final double? f = selectedItem?.factor;
    return (f != null && f > 0) ? f : 1.0;
  }

  void _updatePriceWithFactor() {
    if (selectedUnit != null &&
        selectedUnit!.factor != null &&
        selectedItem != null &&
        selectedItem!.price != null) {
      // Ticket 7079: the item price is for the item's own unit (e.g. box), not
      // for the factor-1 unit. Convert: price ÷ own-unit factor × selected factor.
      priceControlleer.text = unitPriceFromItemPrice(
        itemPrice: selectedItem!.price!,
        itemUnitFactor: _itemUnitFactor(),
        unitFactor: selectedUnit!.factor!,
      ).toStringAsFixed(2);
    }
  }

  void showScannerDialog(BuildContext context) async {
    final bloc = context.read<ResalesBloc>();
    //MobileScannerController controller = MobileScannerController();

    // Request Camera Permission
    //  final permissionStatus = await Permission.camera.request();

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          contentPadding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          content: AspectRatio(
            aspectRatio: 1, // Ensure square aspect ratio
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16), // Match dialog corners
              child: Container(
                color: Colors.black, // Black background for visibility
                child: MobileScanner(
                  // controller: controller,
                  onDetect: (BarcodeCapture barcodeCapture) {
                    final code = barcodeCapture.barcodes.first.rawValue;
                    if (code != null) {
                      bloc.add(ReQRCodeDetected(code,
                          customerAccId: widget.customerAccId));
                      if (kDebugMode) {
                        print('QR Code detected: $code');
                      }
                      Navigator.pop(dialogContext); // Close the dialog
                    }
                  },
                  // onError: (error) {
                  //   print('MobileScanner error: $error');
                  //   ScaffoldMessenger.of(context).showSnackBar(
                  //     SnackBar(content: Text('Scanner Error: $error')),
                  //   );
                  // },
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                // controller.stop();
                Navigator.pop(dialogContext);
              },
              child: const Text('Cancel'),
            ),
          ],
        );
      },
    );
  }

  String _formatPriceField(double? price) =>
      price != null ? price.toStringAsFixed(2) : "0";

  void _handleStateChange(ResalesState state, BuildContext context) {
    if (state is ResalesLoaded) {
      final p = state.selectedClient?.price;
      priceControlleer.text = _formatPriceField(p);
      disControlleer.text = "0";
      disRatioControlleer.text = "0";
      taxControlleer.text = "0";
      qtyControlleer.text = "0";
      selectedItem = state.selectedClient;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _loadSettingsAndUnits();
      });
    }
    if (state is QRCodeScanning || state is QRCodeInitial) {
      // controller.start();

      showScannerDialog(context);
    }

    if (state is QRCodeSuccess) {
      selectedItem = state.item;
      priceControlleer.text = _formatPriceField(state.item.price);
      disControlleer.text = "0";
      disRatioControlleer.text = "0";
      taxControlleer.text = "0";
      qtyControlleer.text = "0";
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _loadSettingsAndUnits();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('QR Code Found: ${state.qrCode}')),
      );
    }
    if (state is ReEditState && !_editStateHandled) {
      // Only handle ReEditState once to prevent resetting controllers on every state change
      _editStateHandled = true;
      // Defer all state changes to after build completes
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;

        idx = state.index;
        myItems = state.items;
        // Populate controllers
        priceControlleer.text = state.salesDtlModel.price.toString();
        disControlleer.text = state.salesDtlModel.disam.toString();
        disRatioControlleer.text = state.salesDtlModel.disratio.toString();
        taxControlleer.text = state.salesDtlModel.tax.toString();
        qtyControlleer.text = state.salesDtlModel.qty.toString();

        // Set selectedItem based on itemId
        selectedItem = myItems.firstWhere(
          (item) => item.name == state.salesDtlModel.itemName,
        );

        // Load units and set selected unit if available
        _loadSettingsAndUnits().then((_) {
          if (mounted) {
            if (state.salesDtlModel.unitid != null) {
              setState(() {
                selectedUnit = itemUnits.firstWhere(
                  (unit) => unit.unitid == state.salesDtlModel.unitid,
                  orElse: () => itemUnits.isNotEmpty
                      ? itemUnits[0]
                      : MobileItemUnitsModel(),
                );
              });
              // Update price with the selected unit's factor
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _updatePriceWithFactor();
              });
            } else if (itemUnits.isNotEmpty) {
              // If no unitid in saved data, use first unit and update price
              setState(() {
                selectedUnit = itemUnits[0];
              });
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _updatePriceWithFactor();
              });
            }
          }
        });
      });
    } else if (state is ReDiscountChanged) {
      disControlleer.text = state.amount.toString();
      disRatioControlleer.text = state.ratio.toString();
    } else if (state is ReDiscountRatioChanged) {
      disControlleer.text = state.amount.toString();
      disRatioControlleer.text = state.ratio.toString();
    }
  }

  Widget _buildDropdown(
      ResalesState state, ResalesBloc bloc, BuildContext context) {
    if (state is QRCodeSuccess) {
      selectedItem = state.item;
      return SearchableItemDropdown(
          items: myItems,
          selecteditem: state.item,
          onItemSelected: (val) {
            if (val != null) {
              selectedItem = val;
              setState(() {
                selectedUnit = null;
                itemUnits = [];
              });
              bloc.add(ReClientSelectedEvent(val,
                  customerAccId: widget.customerAccId));
            }
          },
          width: double.infinity,
          onSearch: (val) {});
    }
    if (state is ReEditState) {
      _handleStateChange(state, context);
    }
    if (state is ResalesLoaded) {
      myItems = state.clients;
      final selectedValue = state.clients
              .any((client) => client.name == state.selectedClient?.name)
          ? state.selectedClient
          : null;

      return SearchableItemDropdown(
          items: myItems,
          selecteditem: selectedValue,
          onItemSelected: (val) {
            if (val != null) {
              selectedItem = val;
              setState(() {
                selectedUnit = null;
                itemUnits = [];
              });
              bloc.add(ReClientSelectedEvent(val,
                  customerAccId: widget.customerAccId));
            }
          },
          width: double.infinity,
          onSearch: (val) {});
    } else if (state is ResalesLoading) {
      return const Center(child: CircularProgressIndicator());
    } else if (state is ResalesError) {
      // Don't show "Failed to fetch clients" error - it will retry automatically
      if (state.message.contains("Failed to fetch clients")) {
        return const Center(child: CircularProgressIndicator());
      }
      return Text(
        state.message,
        style: const TextStyle(color: Colors.red),
      );
    }

    return SearchableItemDropdown(
        items: myItems,
        selecteditem: selectedItem,
        onItemSelected: (val) {
          if (val != null) {
            selectedItem = val;
            bloc.add(ReClientSelectedEvent(val,
                customerAccId: widget.customerAccId));
          }
        },
        width: double.infinity,
        onSearch: (val) {});
  }

  Widget _buildTextFields(ResalesBloc bloc) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        CustomButton(
            text: "اختيار بالباركود",
            onPressed: () {
              bloc.add(ReStartScanning());
            }),
        const SizedBox(
          height: 20,
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            SizedBox(
              width: 100,
              child: CustomTextField(
                onChanged: (value) {},
                hintText: "الكمية",
                controller: qtyControlleer,
              ),
            ),
            SizedBox(
              width: 100,
              child: CustomTextField(
                onChanged: (value) {},
                hintText: "السعر",
                readonly: false,
                controller: priceControlleer,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            SizedBox(
              width: 100,
              child: CustomTextField(
                onChanged: (val) {
                  _handleDiscountChange(bloc, val);
                },
                hintText: "الخصم",
                readonly: true,
                controller: disControlleer,
              ),
            ),
            SizedBox(
              width: 100,
              child: CustomTextField(
                onChanged: (value) {
                  _handleDiscountRatioChange(bloc, value);
                },
                hintText: "الخصم٪",
                readonly: true,
                controller: disRatioControlleer,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: 270,
          child: CustomTextField(
            onChanged: (value) {},
            hintText: "الضريبة",
            controller: taxControlleer,
          ),
        ),
        if (itemUnits.isNotEmpty && isMultiUnitEnabled) ...[
          const SizedBox(height: 12),
          UnitsDropdown(
            units: itemUnits,
            selectedUnit: selectedUnit,
            onUnitSelected: (unit) {
              setState(() {
                selectedUnit = unit;
              });
              // Update price after setState completes
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _updatePriceWithFactor();
              });
            },
            width: 270,
          ),
        ],
      ],
    );
  }

  void _handleDiscountChange(ResalesBloc bloc, String val) {
    double? price = double.tryParse(priceControlleer.text);
    double? discount = double.tryParse(val);
    double? discountRatio = double.tryParse(disRatioControlleer.text);

    if (price != null && discount != null) {
      bloc.add(ReOnDiscountChanged(price,
          amount: discount, ratio: discountRatio ?? 0.0));
    }
  }

  void _handleDiscountRatioChange(ResalesBloc bloc, String value) {
    double? price = double.tryParse(priceControlleer.text);
    double? discount = double.tryParse(disControlleer.text);
    double? ratio = double.tryParse(value);

    if (price != null && ratio != null) {
      bloc.add(ReOnDiscountRatioChanged(
          price: price, amount: discount ?? 0.0, ratio: ratio));
    }
  }

  Widget _buildFooterButtons(
      BuildContext context, double width, ResalesBloc bloc) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        SizedBox(
          width: width * (110 / 366),
          child: CustomButton(
            text: "الغاء",
            fontColor: const Color(0xff000000),
            onPressed: () {
              Navigator.pop(context);
            },
            color: const Color(0xffF3F3F3),
          ),
        ),
        SizedBox(
          width: width * (110 / 366),
          child: CustomButton(
            text: "موافق",
            onPressed: () {
              _handleConfirm(context, bloc);
            },
            color: const Color(0xff39B3BD),
          ),
        ),
      ],
    );
  }

  Future<void> _handleConfirm(BuildContext context, ResalesBloc bloc) async {
    if (widget.isEdit) {
      final double? qtyEdit = double.tryParse(qtyControlleer.text);
      if (qtyEdit == null || qtyEdit <= 0) {
        _showSnackBar("برجاء إدخال كمية صحيحة", context);
        return;
      }
      final SalesDtlModel salesDtlModel = SalesDtlModel(
        innerid: widget.toEdit!.innerid,
        price: double.tryParse(priceControlleer.text),
        disam: double.tryParse(disControlleer.text),
        disratio: double.tryParse(disRatioControlleer.text),
        id: widget.headid.toString(),
        itemId: selectedItem?.itemid.toString(),
        itemName: selectedItem?.name.toString(),
        qty: qtyEdit,
        tax: double.tryParse(taxControlleer.text),
        unitid: selectedUnit?.unitid,
        unitname: selectedUnit?.unitname,
        factor: selectedUnit?.factor,
      );


      if (!context.mounted) return;
      bloc.add(ReEditResalesItemEvent(salesDtlModel, idx));
      Navigator.pop(context);
      return;
    }

    if (selectedItem == null) {
      return;
    }
    if ((selectedItem!.price ?? 0) <= 0) {
      _showSnackBar("لا يمكن اضافة صنف سعره صفر", context);
      return;
    }
    final double? qtyParsed = double.tryParse(qtyControlleer.text);
    if (qtyParsed == null || qtyParsed <= 0) {
      _showSnackBar("برجاء إدخال كمية صحيحة", context);
      return;
    }
    final SalesDtlModel salesDtlModel = SalesDtlModel(
      price: double.tryParse(priceControlleer.text),
      disam: double.tryParse(disControlleer.text),
      disratio: double.tryParse(disRatioControlleer.text),
      id: widget.headid.toString(),
      itemId: selectedItem?.itemid.toString(),
      itemName: selectedItem?.name.toString(),
      qty: qtyParsed,
      tax: double.tryParse(taxControlleer.text),
      unitid: selectedUnit?.unitid,
      unitname: selectedUnit?.unitname,
      factor: selectedUnit?.factor,
    );

    if (!context.mounted) return;
    bloc.add(ReAddClientToResalesEvent(salesDtlModel, widget.allDtl));
    Navigator.pop(context);
  }

  void _showSnackBar(String message, BuildContext context) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 2),
        ),
      );
    });
  }
}
