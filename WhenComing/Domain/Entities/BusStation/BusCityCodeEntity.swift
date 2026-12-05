//
//  BusCityCodeEntity.swift
//  WhenComing
//
//  Created by jh on 9/4/25.
//


struct BusCityCodeEntity: Hashable {
    static let seoul = BusCityCodeEntity(code: 11, name: "서울특별시")

    let code: Int
    let name: String
}

