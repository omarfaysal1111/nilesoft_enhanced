import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:http/http.dart' as http;
import 'package:nilesoft_erp/layers/data/repositories/local_repositories/local_areas_repo_impl.dart';
import 'package:nilesoft_erp/layers/data/repositories/remote_repositories/add_customer_repo_impl.dart';
import 'package:nilesoft_erp/layers/domain/models/baisc_response.dart';
import 'package:nilesoft_erp/layers/domain/models/city.dart';
import 'package:nilesoft_erp/layers/presentation/pages/AddCustomer/bloc/add_customer_event.dart';
import 'package:nilesoft_erp/layers/presentation/pages/AddCustomer/bloc/add_customer_state.dart';

class AddCustomerBloc extends Bloc<AddCustomerEvent, AddCustomerState> {
  AddCustomerBloc() : super(AddCustomerInit()) {
    on<OnAddCustomerInit>(_onAddCustomerInit);
    on<OnAreaSelected>(_onAreaSelected);
    on<OnCitySelected>(_onCitySelected);
    on<OnGovSelected>(_onGovSelected);
    on<OnAddCustomer>(_onAddCustomer);
  }

  Future<void> _onAddCustomerInit(
      OnAddCustomerInit event, Emitter<AddCustomerState> emit) async {
    LocalsAreasRepoImpl localsAreasRepoImpl = LocalsAreasRepoImpl();
    List<CityModel> areas =
        await localsAreasRepoImpl.getAreas(tableName: "areas");
    List<CityModel> cities =
        await localsAreasRepoImpl.getAreas(tableName: "cities");
    List<CityModel> govs =
        await localsAreasRepoImpl.getAreas(tableName: "govs");
    emit(AreasLoaded(areas: areas, cities: cities, govs: govs));
  }

  Future<void> _onAreaSelected(
      OnAreaSelected event, Emitter<AddCustomerState> emit) async {
    if (state is AreasLoaded) {
      final currentState = state as AreasLoaded;
      emit(currentState.copyWith(selectedArea: event.selectedArea));
    }
  }

  Future<void> _onCitySelected(
      OnCitySelected event, Emitter<AddCustomerState> emit) async {
    if (state is AreasLoaded) {
      final currentState = state as AreasLoaded;
      emit(currentState.copyWith(selectedCity: event.selectedCity));
    }
  }

  Future<void> _onGovSelected(
      OnGovSelected event, Emitter<AddCustomerState> emit) async {
    if (state is AreasLoaded) {
      final currentState = state as AreasLoaded;
      emit(currentState.copyWith(selectedGov: event.selectedGov));
    }
  }

  Future<void> _onAddCustomer(
      OnAddCustomer event, Emitter<AddCustomerState> emit) async {
    // Restored after a failure so the form (and what the rep typed) stays on screen.
    final AddCustomerState formState = state;
    try {
      AddCustomerRepoImpl addCustomerRepoImpl = AddCustomerRepoImpl();
      ResponseModel res =
          await addCustomerRepoImpl.addCustomer(customer: event.customerModel);
      if (kDebugMode) {
        print(res);
      }
      if (res.message == 0) {
        emit(AddCustomerSucc(msg: res.message.toString()));
        return;
      }
      emit(AddCustomerFailed(message: rejectionMessage(res.myerrorList)));
    } catch (e) {
      if (kDebugMode) {
        print("Add customer failed: $e");
      }
      emit(AddCustomerFailed(message: exceptionMessage(e)));
    }
    emit(formState);
  }

  /// Reason sent by `fastcustomers/addnew` when it refuses the customer.
  static String rejectionMessage(List<dynamic>? errors) {
    final List<String> reasons = [];
    for (final dynamic error in errors ?? const []) {
      if (error is! Map) continue;
      final String code = (error['errCode'] ?? '').toString().trim();
      if (code == 'myNameIsRepeated') {
        reasons.add("اسم العميل مكرر");
      } else if (code == 'myNoName') {
        reasons.add("من فضلك اكتب اسم العميل");
      } else if (code.isNotEmpty) {
        reasons.add(code);
      }
    }
    if (reasons.isEmpty) {
      return "حدث خطأ في الخادم، لم يتم حفظ العميل";
    }
    return reasons.join(" - ");
  }

  static String exceptionMessage(Object e) {
    if (e is SocketException) {
      return "لا يوجد اتصال، لم يتم حفظ العميل";
    }
    if (e is http.ClientException) {
      // The request may have reached the server before the connection dropped.
      return "انقطع الاتصال أثناء الحفظ، حدّث البيانات وتأكد من العميل قبل إعادة المحاولة";
    }
    if (e.toString().contains("401")) {
      return "انتهت صلاحية الجلسة. يرجى تسجيل الدخول مرة أخرى";
    }
    return "حدث خطأ في الخادم، لم يتم حفظ العميل";
  }
}
