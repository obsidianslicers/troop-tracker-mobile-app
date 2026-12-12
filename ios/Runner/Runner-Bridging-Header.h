// The CocoaPods header path, or the module when plugins come from Swift Package Manager.
#if __has_include(<firebase_messaging/FLTFirebaseMessagingPlugin.h>)
#import <firebase_messaging/FLTFirebaseMessagingPlugin.h>
#else
@import firebase_messaging;
#endif
#import "GeneratedPluginRegistrant.h"
