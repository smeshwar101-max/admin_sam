        return duplicate;
      }
    }

    final actorName = requesterName.trim().isNotEmpty
        ? requesterName.trim()
        : (controller.currentAdmin?.name.trim().isNotEmpty == true
            ? controller.currentAdmin!.name.trim()
            : 'مستخدم سام إنرجي');

    final order = OrderModel(
      id: 'ord_${DateTime.now().microsecondsSinceEpoch}',
      storeId: store.id,
      storeName: store.name,
      requesterName: actorName,
      linkedStudyId: linkedStudyId,
      totalAmount: totalAmount < 0 ? 0.0 : totalAmount,
      status: OrderStatus.pending,
      createdAt: DateTime.now(),
    );
    controller.createOrder(order);
    return order;
  }
}
