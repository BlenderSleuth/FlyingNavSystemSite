# Async Pathfinding

Unreal's `Move To` task, and `AI Move To`, search for their path on the game thread. In a large or detailed level, a long search can drop the frame rate. This page builds a `Move To` task for behavior trees that searches on another thread instead, first in Blueprint and then in C++.

## When you need it {#when}

Most levels are fine with the built-in `Move To`. You might need an async task if:

- the frame rate hitches when your AIs repath, and profiling (for example with Unreal Insights) shows the time is spent in pathfinding on the game thread;
- lots of AIs pick new paths at the same time;
- your level is large and/or detailed, with a small `Max Detail Size`.

Apart from moving to async, you can also try making the searches cheaper: a larger `Max Detail Size`, a faster algorithm, `Use Unit Cost`, or a `Max Iterations` limit. See [Pathfinding](usage.md#pathfinding).

The task below uses the same async pathfinding as the [Find Path To Actor Asynchronously](blueprint-nodes.md#pathfind-actor) node and [`FindPathAsync`](cpp-api.md#async) in C++, so the same rules apply: results arrive on a later frame, and only `Max Concurrent Pathfinding Queries` searches run at once.

## A Blueprint task {#blueprint-task}

This task finds a path to the actor in a blackboard key, follows it, and succeeds when it gets there.

1. Create a new Blueprint Class, and pick `BTTask_BlueprintBase` as its parent (search for it under `All Classes`). Call it `BTTask_FlyingMoveTo`.
2. Add three variables:
    - `TargetKey`, a `Blackboard Key Selector`. Tick `Instance Editable` so you can pick the key in the behavior tree.
    - `bAborted`, a `Boolean`.
    - `Controller`, an `AI Controller` object reference.

### Execute

Add `Event Receive Execute AI`, which runs when the behavior tree starts the task:

![Receive Execute AI: set bAborted and Controller, Find Path To Actor Asynchronously, then a Branch on bAborted, a Branch on the result being Success, Bind Event to Move Completed and Request Move, or Finish Execute if it failed](images/async-pathfinding/task-execute.png)

1. Set `bAborted` to false, and store the `Owner Controller` in `Controller`.
2. Call [Find Path To Actor Asynchronously](blueprint-nodes.md#pathfind-actor). The goal actor comes from `Get Blackboard Value as Actor` with `TargetKey`, and the path starts at the controlled pawn's location. Use the pawn as the `Pathfinding Context`.
3. When it's `Completed`, check `bAborted` first: if the task was aborted while the path was being found, do nothing.
4. If [Get Pathfinding Result](blueprint-nodes.md#getpathfindingresult) is `Success`, bind an `OnMoveCompleted` event to the controller's `On Move Completed`, then follow the path with [Request Move](blueprint-nodes.md#request-move). Otherwise, call `Finish Execute` with `Success` unticked.

### Move completed

Add the custom event `OnMoveCompleted` (the `Create Event` node can make it for you, with the right signature):

![OnMoveCompleted: Unbind Event from Move Completed, then Finish Execute, succeeding if the result equals Success](images/async-pathfinding/task-move-completed.png)

It unbinds itself, then finishes the task, succeeding if the move's `Result` is `Success`.

### Abort

Add `Event Receive Abort AI`, which runs when the behavior tree stops the task early, for example when a decorator aborts it:

![Receive Abort AI: set bAborted, Unbind Event from Move Completed, Stop Movement, then Finish Abort](images/async-pathfinding/task-abort.png)

It sets `bAborted`, unbinds `OnMoveCompleted`, stops the pawn, and calls `Finish Abort`. A Blueprint can't cancel the path search, which is why the `Completed` pin checks `bAborted`.

### Using it

In your behavior tree, use `BTTask_FlyingMoveTo` in place of `Move To`, and set its `Target Key`. In the [Quick Start](start.md#step-10-build-the-behavior-tree)'s behavior tree, it replaces the `Move To` after the `Wait`, with `Target Key` set to `TargetActor`.

Request Move has no acceptable radius, so the pawn flies right to the end of the path. The C++ task below adds one.

## A C++ task {#cpp-task}

The C++ version follows the same steps as Unreal's own `Move To` task: it starts the search, then waits for the move to finish. It also adds an `Acceptable Radius`, and cancels the search properly when it's aborted.

Add `AIModule`, `GameplayTasks`, `NavigationSystem` and `FlyingNavSystem` to your module's dependencies (see [Setting up your module](cpp-api.md#setup)).

```cpp
// BTTask_FlyingMoveTo.h
#pragma once

#include "CoreMinimal.h"
#include "BehaviorTree/Tasks/BTTask_BlackboardBase.h"
#include "FlyingNavFunctionLibrary.h"
#include "BTTask_FlyingMoveTo.generated.h"

// Moves to the actor in the selected blackboard key, finding the path on another thread.
UCLASS()
class UBTTask_FlyingMoveTo : public UBTTask_BlackboardBase
{
    GENERATED_BODY()

public:
    UBTTask_FlyingMoveTo();

    // How close to the end of the path the pawn needs to get.
    UPROPERTY(EditAnywhere, Category = Node)
    float AcceptableRadius = 200.f;

protected:
    virtual EBTNodeResult::Type ExecuteTask(UBehaviorTreeComponent& OwnerComp, uint8* NodeMemory) override;
    virtual EBTNodeResult::Type AbortTask(UBehaviorTreeComponent& OwnerComp, uint8* NodeMemory) override;

private:
    void OnPathFound(uint32 QueryID, ENavigationQueryResult::Type Result, FNavPathSharedPtr Path);

    TWeakObjectPtr<UBehaviorTreeComponent> OwnerCompPtr;
    FlyingNavSystem::FAsyncPathQueryHandle PathQuery = FlyingNavSystem::FAsyncPathQueryHandle::InvalidHandle;
};
```

```cpp
// BTTask_FlyingMoveTo.cpp
#include "BTTask_FlyingMoveTo.h"

#include "AIController.h"
#include "BehaviorTree/BlackboardComponent.h"
#include "NavData/FlyingNavigationData.h"
#include "Navigation/PathFollowingComponent.h"
#include "NavigationSystem.h"

UBTTask_FlyingMoveTo::UBTTask_FlyingMoveTo()
{
    NodeName = TEXT("Flying Move To");
    // One task object per behavior tree, so it can remember its own query.
    bCreateNodeInstance = true;
    BlackboardKey.AddObjectFilter(this, GET_MEMBER_NAME_CHECKED(UBTTask_FlyingMoveTo, BlackboardKey), AActor::StaticClass());
}

EBTNodeResult::Type UBTTask_FlyingMoveTo::ExecuteTask(UBehaviorTreeComponent& OwnerComp, uint8* NodeMemory)
{
    AAIController* Controller = OwnerComp.GetAIOwner();
    APawn* Pawn = Controller ? Controller->GetPawn() : nullptr;
    const AActor* Target = Cast<AActor>(OwnerComp.GetBlackboardComponent()->GetValueAsObject(GetSelectedBlackboardKey()));
    UNavigationSystemV1* NavSys = FNavigationSystem::GetCurrent<UNavigationSystemV1>(OwnerComp.GetWorld());
    AFlyingNavigationData* NavData = UFlyingNavFunctionLibrary::GetFlyingNavigationData(Pawn);
    if (!Pawn || !Target || !NavSys || !NavData)
    {
        return EBTNodeResult::Failed;
    }

    // The controller is the query's owner, so its Flying Object Interface settings are used.
    FPathFindingQuery Query(Controller, *NavData, Pawn->GetNavAgentLocation(), Target->GetActorLocation());
    OwnerCompPtr = &OwnerComp;
    PathQuery = UFlyingNavFunctionLibrary::FindPathAsync(NavSys,
                                                         Pawn->GetNavAgentPropertiesRef(),
                                                         Query,
                                                         FNavPathQueryDelegate::CreateUObject(this, &UBTTask_FlyingMoveTo::OnPathFound));
    return PathQuery.IsValid() ? EBTNodeResult::InProgress : EBTNodeResult::Failed;
}

void UBTTask_FlyingMoveTo::OnPathFound(uint32 QueryID, ENavigationQueryResult::Type Result, FNavPathSharedPtr Path)
{
    PathQuery = FlyingNavSystem::FAsyncPathQueryHandle::InvalidHandle;
    UBehaviorTreeComponent* OwnerComp = OwnerCompPtr.Get();
    AAIController* Controller = OwnerComp ? OwnerComp->GetAIOwner() : nullptr;
    if (!Controller)
    {
        return;
    }
    if (Result != ENavigationQueryResult::Success)
    {
        FinishLatentTask(*OwnerComp, EBTNodeResult::Failed);
        return;
    }

    FAIMoveRequest MoveRequest(Path->GetDestinationLocation());
    MoveRequest.SetAcceptanceRadius(AcceptableRadius);
    const FAIRequestID RequestID = Controller->GetPathFollowingComponent()->RequestMove(MoveRequest, Path);
    if (!RequestID.IsValid())
    {
        FinishLatentTask(*OwnerComp, EBTNodeResult::Failed);
        return;
    }

    // The task finishes when the move does (UBTTaskNode::OnMessage finishes it).
    WaitForMessage(*OwnerComp, UBrainComponent::AIMessage_MoveFinished, RequestID);
    WaitForMessage(*OwnerComp, UBrainComponent::AIMessage_RepathFailed);
}

EBTNodeResult::Type UBTTask_FlyingMoveTo::AbortTask(UBehaviorTreeComponent& OwnerComp, uint8* NodeMemory)
{
    // An aborted search never calls OnPathFound.
    if (PathQuery.IsValid())
    {
        UFlyingNavFunctionLibrary::AbortAsyncFindPathRequest(FNavigationSystem::GetCurrent<UNavigationSystemV1>(OwnerComp.GetWorld()), PathQuery);
        PathQuery = FlyingNavSystem::FAsyncPathQueryHandle::InvalidHandle;
    }
    if (AAIController* Controller = OwnerComp.GetAIOwner())
    {
        Controller->StopMovement();
    }
    return EBTNodeResult::Aborted;
}
```

`bCreateNodeInstance` gives each behavior tree its own task object, so the task can keep the query handle in a member. When the path arrives, it requests the move and waits for the path following component's `MoveFinished` message, which finishes the task through `UBTTaskNode::OnMessage`.

## Things to watch for {#gotchas}

- **The path arrives on a later frame**, and not while the game is paused, unless `Deliver Pathfinding Results While Paused` is on. Until then, the pawn carries on with whatever it was doing.
- **Searches queue up.** Only `Max Concurrent Pathfinding Queries` searches run at once, so with lots of AI picking new paths at the same time, some wait for others to finish. See [Project and world settings](usage.md#project-settings).
- **A moving target.** The Blueprint task's path is found again when the target moves further than `Tether Distance` from the end of it, as with any [Find Path To Actor Asynchronously](blueprint-nodes.md#pathfind-actor) path. The C++ task finds a path to where the target was when it started. Either way, running the task again, as the Quick Start's `Wait` and `Sequence` do, keeps the AI following.
- **Goals in unloaded space** give partial paths, or none. See [Paths into unloaded space](level-streaming.md#unloaded-space).
