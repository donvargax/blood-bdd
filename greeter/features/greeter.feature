Feature: A server that greets over HTTP

  @ID-GREET-01 @smoke
  Scenario Outline: The server says what it was configured to say
    Given a server that greets with "<greeting>"
    When the client asks for "/"
    Then the answer is 200 "<greeting>"

    Examples:
      | greeting  |
      | hello     |
      | good day  |

  @ID-GREET-02
  Scenario: An unknown page
    Given a server that greets with "hello"
    When the client asks for "/nothing"
    Then the answer is 404 "no such page"

  @ID-GREET-03
  Scenario: The server stops when asked
    Given a server that greets with "hello"
    When the client asks for "/quit"
    Then the answer is 200 "bye"
    And the server has stopped with status 3
