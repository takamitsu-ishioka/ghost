English | [日本語](./civilization.ja.md)

# Ghost's Place in Civilization

> **The Internet connected machines.**  
> **The Web connected documents.**  
> **Ghost connects subjects.**  

## 1. Definition

Ghost is a layer that **wraps** every **information-processing subject** (humans, organizations, machines).  
It has the following two functions.  

| Function | What it does | What it means for the subject |
|---|---|---|
| **External function** | Enables communication in natural language | You can talk with anyone and anything |
| **Internal function** | Reduces the amount of computation for the information-processing subject | You don't have to do what doesn't need to be done by you |

```mermaid
flowchart LR
    subgraph GA["Ghost"]
        A(("Human<br/>Computation↓"))
    end
    subgraph GB["Ghost"]
        B(("Organization<br/>Computation↓"))
    end
    subgraph GC["Ghost"]
        C(("Machine<br/>Computation↓"))
    end
    GA <-->|"Natural language"| GB
    GB <-->|"Natural language"| GC
    GA <-->|"Natural language"| GC
```

*Figure 1: Ghost wraps the subject. It talks with the outside in natural language (external) and reduces the computation of the subject inside (internal).*  

## 2. Civilization has lowered two costs

To live, an subject must interact with other subjects (**communication**) and think for itself (**computation**).  
Many of civilization's great inventions have lowered one of these two costs.  

| Invention | Cost of communication | Cost of computation |
|---|---|---|
| Writing | Conveys across time | No need to memorize |
| Printing | Conveys to many people | — |
| Telephone | Talk across distance | — |
| Computer | — | No need to do calculations with fixed procedures |
| Internet and Web | Reach machines and documents all over the world | — |
| Generative AI | — | Even work without fixed procedures can be delegated |
| **Ghost** | **Agents talk with each other in natural language** | **Reduces the amount subjects process themselves** |

*The classification in the table is rough, and only the main effects are listed.*  

Ghost is not a new AI.  
By placing the cheap computation of generative AI **in a form that wraps the subject**, it lowers the cost of communication as well.  
Two costs that have been lowered separately come together here in a single layer.  

## 3. Its place within civilization

```mermaid
flowchart TB
    subgraph S["Activities of civilization (work, education, medicine, government, justice)"]
        direction LR
        subgraph G1["Ghost"]
            A(("Human"))
        end
        subgraph G2["Ghost"]
            B(("Organization"))
        end
        subgraph G3["Ghost"]
            C(("Machine"))
        end
        G1 <-->|"Carries meaning"| G2
        G2 <-->|"Carries meaning"| G3
    end
    S --- W["<b>Web</b>: carries documents"]
    W --- N["<b>Internet</b>: carries bits"]
    style G1 fill:#fde68a,stroke:#b45309,color:#1f2937
    style G2 fill:#fde68a,stroke:#b45309,color:#1f2937
    style G3 fill:#fde68a,stroke:#b45309,color:#1f2937
```

*Figure 2: By wrapping subjects, Ghost comes in between the subjects and the communication network. (Some Ghosts do not use the Web.)*  

Until now, **human labor** has filled the space between subjects and the communication network.  
Copying information into application forms. Memorizing technical terms. Learning how to operate screens. Gathering for meetings. Writing reports.  
All of these are computation spent adapting oneself to the other side's convenience.  

Ghost takes on this gap.  

## 4. Why natural language?

If each subject speaks differently, you need a separate interpreter for each counterpart.  
With *N* subjects, there are *N*(*N* − 1) / 2 combinations.  
With a common language, *N* Ghosts are enough.  

![Without Ghost, six sets of conventions are needed. With Ghost, four Ghosts talk in natural language](./images/civilization_natural_language.en.svg)

*Figure 3: The case of four subjects.*  

There is no need to decide on a new common language.  
This is because humans have had natural language from the start.  

## 5. Wrapping can be repeated

An entire organization can be wrapped. The humans and machines inside it can each be wrapped too.  
Seen from outside, each of them is the same: a single Ghost.  

```mermaid
flowchart LR
    U["An outside subject's Ghost"] <-->|"Natural language"| O
    subgraph O["Company's Ghost"]
        subgraph P["Development department's Ghost"]
            subgraph H1["Ghost"]
                h1(("Employee"))
            end
            subgraph M1["Ghost"]
                m1(("Machine"))
            end
            H1 <--> M1
        end
        subgraph Q["Sales department's Ghost"]
            subgraph H2["Ghost"]
                h2(("Employee"))
            end
        end
        P <--> Q
    end
```

*Figure 4: You only need to ask the company's Ghost. The outside does not need to know who or what answered inside.*  

It may look as though humans are using AI, but seen from another side, **humans and organizations are inside the AI**.  

No central registry and no overall designer are needed.  
This is the same as how [civilization has no designer](https://note.com/kisaburo_y/n/n1442d8616119).  

## 6. The work that remains for humans

Even when Ghost takes on computation, it does not take on the following three.  

- **Wishing**
- **Choosing**
- **Taking responsibility**

Every Ghost always has a human or organization that bears responsibility for it.  
That party must be able to observe, correct, and stop the Ghost at any time.  

## 7. Example: Justice

[On-Demand and Ad Hoc Justice (ODAHJ)](https://github.com/takamitsu-ishioka/odahj) is a proposal for a system that creates a court for each case.  

- **External function**: Citizens who do not know legal terminology can also take part in trials more easily. There is no need to gather in one place.
- **Internal function**: Even part-time adjudicators can prepare more easily in limited time.

## 8. What cannot yet be said

This is a vision, not a proven fact.  

- **Cost of verification**: Verifying Ghost's work is also computation. The internal function holds only when **verifying is cheaper than doing it yourself**.
- **Ambiguity of natural language**: Being able to carry on a conversation is different from conveying things correctly.
- **Distance from implementation**: The current implementation is a prototype that lets you ask questions of a developer's knowledge over a LAN ([README](../README.md)). Nothing yet wraps an entire organization or machine.
