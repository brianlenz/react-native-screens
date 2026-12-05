import React, { useCallback, useState } from 'react';
import {
  Button,
  StyleSheet,
  Text,
  View,
  type LayoutChangeEvent,
} from 'react-native';
import { NavigationContainer } from '@react-navigation/native';
import { createNativeStackNavigator } from '@react-navigation/native-stack';
import { SafeAreaView } from 'react-native-screens/experimental';

// Reproducer for #5473: on iOS the experimental SafeAreaView reads the
// provider's insets once in didMoveToWindow (before the RNSScreenView has
// been laid out, so it reads 0) and then relies solely on the provider's
// RNSSafeAreaDidChange notification to recover. If that single notification
// is missed (or the Fabric state commit is dropped), the view keeps a top
// inset of 0 and its content draws under the status bar until some unrelated
// inset change happens.
//
// The natural trigger is a race, so this branch forces it deterministically:
// the first commit disables the observer registration in
// RNSSafeAreaViewComponentView.mm, which makes this screen fail on every
// open. The second commit applies the proposed fix (re-validate in
// layoutSubviews), after which the screen renders correctly even with the
// observer still disabled.

const Stack = createNativeStackNavigator();

function HomeScreen({ navigation }: any) {
  return (
    <View style={styles.center}>
      <Button
        title="Open SafeAreaView screen"
        onPress={() => navigation.navigate('SafeArea')}
      />
    </View>
  );
}

function SafeAreaScreen() {
  const [topInset, setTopInset] = useState<number | null>(null);
  const onLayout = useCallback((e: LayoutChangeEvent) => {
    setTopInset(Math.round(e.nativeEvent.layout.y));
  }, []);

  return (
    <SafeAreaView edges={{ top: true, bottom: true }} style={styles.screen}>
      <View style={styles.header} onLayout={onLayout}>
        <Text style={styles.headerText}>
          Header — top inset {topInset ?? '…'}
        </Text>
      </View>
      <View style={styles.body}>
        <Text style={styles.description}>
          Expected: the red header starts below the status bar and the inset
          above equals the status bar height.
        </Text>
        <Text style={styles.description}>
          Bug: the header is drawn under the status bar (clock / battery on
          top of it) and the inset stays 0 until something else changes the
          safe area (e.g. show and dismiss the keyboard, rotate).
        </Text>
      </View>
    </SafeAreaView>
  );
}

export default function Test5473() {
  return (
    <NavigationContainer>
      <Stack.Navigator>
        <Stack.Screen name="Home" component={HomeScreen} />
        <Stack.Screen
          name="SafeArea"
          component={SafeAreaScreen}
          options={{ headerShown: false }}
        />
      </Stack.Navigator>
    </NavigationContainer>
  );
}

const styles = StyleSheet.create({
  center: { flex: 1, justifyContent: 'center', alignItems: 'center' },
  screen: { flex: 1, backgroundColor: '#fff' },
  header: {
    height: 56,
    backgroundColor: '#d9534f',
    justifyContent: 'center',
    paddingHorizontal: 16,
  },
  headerText: { color: '#fff', fontWeight: '600', fontSize: 16 },
  body: { padding: 16, gap: 12 },
  description: { fontSize: 14 },
});
