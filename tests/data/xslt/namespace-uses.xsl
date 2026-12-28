<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:d="urn:d" xmlns:p="urn:p"
  exclude-result-prefixes="xs f d p">
  <!-- namespace nodes with grouping, merging, accumulators, xsl:evaluate,
       messages and functions -->
  <xsl:output indent="yes"/>
  <xsl:mode use-accumulators="#all"/>
  <xsl:accumulator name="last" initial-value="()" as="node()*">
    <xsl:accumulator-rule match="*" select="$value, namespace::p"/>
  </xsl:accumulator>
  <!-- (no rule matches a namespace node) -->
  <xsl:accumulator name="count" initial-value="0">
    <xsl:accumulator-rule match="namespace::*|*" select="$value + 1"/>
  </xsl:accumulator>
  <xsl:template match="/">
    <out>
      <accumulator><xsl:value-of select="accumulator-after('last')/name(..), accumulator-after('count')"/></accumulator>
      <xsl:for-each-group select="//namespace::*" group-starting-with="namespace::p">
        <starting><xsl:value-of select="current-group()/name()"/></starting>
      </xsl:for-each-group>
      <xsl:for-each-group select="//namespace::*" group-ending-with="namespace::xml">
        <ending><xsl:value-of select="current-group()/name()"/></ending>
      </xsl:for-each-group>
      <xsl:merge>
        <xsl:merge-source select="/*/*[1]/namespace::*"><xsl:merge-key select="name()"/></xsl:merge-source>
        <xsl:merge-source select="/*/*[2]/namespace::*"><xsl:merge-key select="name()"/></xsl:merge-source>
        <xsl:merge-action>
          <merged key="{current-merge-key()}"><xsl:value-of select="current-merge-group()/name(..)"/></merged>
        </xsl:merge-action>
      </xsl:merge>
      <evaluate>
        <xsl:evaluate xpath="'/*/namespace::p'" context-item="/"/>
        <xsl:evaluate xpath="'count(//*/@p:x), count(//b)'" context-item="/" namespace-context="/*/namespace::p"/>
        <xsl:evaluate xpath="'name(), string(.)'" context-item="/*/namespace::p"/>
      </evaluate>
      <entity>
        <xsl:for-each select="/*/namespace::p">
          <xsl:value-of select="'[', unparsed-entity-uri('x'), unparsed-entity-public-id('x'), unparsed-entity-uri('x', .), ']'"/>
        </xsl:for-each>
      </entity>
      <message>
        <xsl:try>
          <xsl:message terminate="yes" select="/*/namespace::p"/>
          <xsl:catch><xsl:value-of select="$err:value" xmlns:err="http://www.w3.org/2005/xqt-errors"/></xsl:catch>
        </xsl:try>
      </message>
      <property><xsl:value-of select="system-property('xsl:supports-namespace-axis')"/></property>
    </out>
  </xsl:template>
</xsl:stylesheet>
