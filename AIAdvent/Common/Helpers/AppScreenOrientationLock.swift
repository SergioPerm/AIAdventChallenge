//
//  AppScreenOrientationLock.swift
//  AIAdvent
//
//  Created by Sergio Lechini on 07.08.2021.
//  Copyright © 2021 Sergio Lechini. All rights reserved.
//

import UIKit

struct AppScreenOrientationLock {

    static func lock(_ orientation: UIInterfaceOrientationMask) {
    
        if let delegate = UIApplication.shared.delegate as? AppDelegate {
            delegate.orientationLock = orientation
        }
    }

    static func applyCurrentOrientation() {
        UIDevice.current.setValue(UIDevice.current.orientation.rawValue, forKey: "orientation")
        UIView.setAnimationsEnabled(true)
    }
    
    /// OPTIONAL Added method to adjust lock and rotate to the desired orientation
    static func lock(_ orientation: UIInterfaceOrientationMask, andRotateTo rotateOrientation:UIInterfaceOrientation) {
   
        self.lock(orientation)
    
        UIDevice.current.setValue(rotateOrientation.rawValue, forKey: "orientation")
        UINavigationController.attemptRotationToDeviceOrientation()
    }
    
    static func getOrientation() -> UIInterfaceOrientationMask {
        if let delegate = UIApplication.shared.delegate as? AppDelegate {
            return delegate.orientationLock
        }
        return .all
    }

}
