import MetalPerformanceShadersGraph

/// Changes the weights of a net a little with every batch, on the graphics chip. The usual way: AdamW.
/// Without dropout: the one of MPSGraph switched almost everything off, and so few rounds do not need it.
final class Trainer {
    private static let speed = 1.5e-4, fade = 0.02
    private let graph = MPSGraph(), device: MPSGraphDevice, queue: MTLCommandQueue, batch: Int
    private let input, wanted, rate, loss: MPSGraphTensor
    private var shapes: [[NSNumber]] = [], variables: [MPSGraphTensor] = [], updates: [MPSGraphOperation] = []
    private var steps = 0.0

    init(_ net: WakeNet, on device: MTLDevice, _ queue: MTLCommandQueue, batch: Int) {
        (self.device, self.queue, self.batch) = (MPSGraphDevice(mtlDevice: device), queue, batch)
        let graph = graph, channels = net.shape.channels, hidden = net.shape.hidden, layers = channels.count - 1, flat = channels.last! * 60
        func number(_ value: Double) -> MPSGraphTensor { graph.constant(value, dataType: .float32) }
        func numbers(_ values: [Int]) -> [NSNumber] { values.map { $0 as NSNumber } }
        for layer in 1...layers { shapes += [numbers([channels[layer], channels[layer - 1], 3, 3]), numbers([1, channels[layer], 1, 1])] }
        shapes += [numbers([hidden, flat]), numbers([1, hidden]), numbers([1, hidden]), numbers([1, 1])]
        let variables = zip(net.weights, shapes).map { weights, shape in
            graph.variable(with: weights.withUnsafeBytes { Data($0) }, shape: shape, dataType: .float32, name: nil)
        }
        self.variables = variables
        input = graph.placeholder(shape: numbers([batch, 1, WakeNet.frames, WakeNet.bands]), name: nil)
        wanted = graph.placeholder(shape: numbers([batch, 1]), name: nil)
        rate = graph.placeholder(shape: [1], name: nil)

        let way = MPSGraphConvolution2DOpDescriptor(strideInX: 2, strideInY: 2, dilationRateInX: 1, dilationRateInY: 1, groups: 1, paddingLeft: 1, paddingRight: 1,
                                                    paddingTop: 1, paddingBottom: 1, paddingStyle: .explicit, dataLayout: .NCHW, weightsLayout: .OIHW)!
        func dense(_ value: MPSGraphTensor, _ at: Int) -> MPSGraphTensor {
            graph.addition(graph.matrixMultiplication(primary: value, secondary: graph.transposeTensor(variables[at], dimension: 0, withDimension: 1, name: nil), name: nil), variables[at + 1], name: nil)
        }
        var value = input
        for layer in 0..<layers {
            value = graph.reLU(with: graph.addition(graph.convolution2D(value, weights: variables[layer * 2], descriptor: way, name: nil), variables[layer * 2 + 1], name: nil), name: nil)
        }
        value = graph.reshape(value, shape: numbers([batch, flat]), name: nil)
        value = dense(graph.reLU(with: dense(value, layers * 2), name: nil), layers * 2 + 2)
        let far = graph.negative(with: graph.absolute(with: value, name: nil), name: nil)
        let soft = graph.logarithm(with: graph.addition(number(1), graph.exponent(with: far, name: nil), name: nil), name: nil)
        let miss = graph.subtraction(graph.maximum(value, number(0), name: nil), graph.multiplication(value, wanted, name: nil), name: nil)
        loss = graph.mean(of: graph.addition(miss, soft, name: nil), axes: [0, 1], name: nil)

        let slopes = graph.gradients(of: loss, with: variables, name: nil)
        for (variable, shape) in zip(variables, shapes) {
            let nothing = Data(count: shape.reduce(4) { $0 * $1.intValue })
            func average(_ of: MPSGraphTensor, _ keep: Double) -> MPSGraphTensor {
                let old = graph.variable(with: nothing, shape: shape, dataType: .float32, name: nil)
                let new = graph.addition(graph.multiplication(old, number(keep), name: nil), graph.multiplication(of, number(1 - keep), name: nil), name: nil)
                updates.append(graph.assign(old, tensor: new, name: nil))
                return new
            }
            let slope = slopes[variable]!, way = average(slope, 0.9), spread = graph.squareRoot(with: average(graph.square(with: slope, name: nil), 0.999), name: nil)
            let change = graph.multiplication(rate, graph.division(way, graph.addition(spread, number(1e-8), name: nil), name: nil), name: nil)
            let kept = graph.multiplication(variable, number(1 - Self.speed * Self.fade), name: nil)
            updates.append(graph.assign(variable, tensor: graph.subtraction(kept, change, name: nil), name: nil))
        }
    }

    func step(_ sounds: [Float], _ answers: [Float]) {
        steps += 1
        let now = Float(Self.speed * sqrt(1 - pow(0.999, steps)) / (1 - pow(0.9, steps)))
        autoreleasepool {
            _ = graph.run(with: queue, feeds: [input: data(sounds, input.shape!), wanted: data(answers, wanted.shape!), rate: data([now], [1])], targetTensors: [loss], targetOperations: updates)
        }
    }

    private func data(_ values: [Float], _ shape: [NSNumber]) -> MPSGraphTensorData {
        MPSGraphTensorData(device: device, data: values.withUnsafeBytes { Data($0) }, shape: shape, dataType: .float32)
    }

    /// As WakeNet reads them.
    var weights: Data {
        let reads = variables.map { graph.read($0, name: nil) }, results = graph.run(with: queue, feeds: [:], targetTensors: reads, targetOperations: nil)
        return zip(reads, shapes).reduce(into: Data()) { all, one in
            var values = [Float](repeating: 0, count: one.1.reduce(1) { $0 * $1.intValue })
            results[one.0]!.mpsndarray().readBytes(&values, strideBytes: nil)
            values.withUnsafeBytes { all.append(contentsOf: $0) }
        }
    }
}
