<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:d="urn:d" xmlns:p="urn:p"
  exclude-result-prefixes="xs f d p">
  <!-- namespace nodes copied into an element -->
  <xsl:output indent="yes"/>
  <xsl:mode name="identity" on-no-match="shallow-copy"/>
  <xsl:template match="/">
    <xsl:variable name="n" select="/*/*[1]/namespace::*"/>
    <out>
      <copy><xsl:for-each select="$n[name() ne '']"><xsl:sort select="name()" order="descending"/><xsl:copy/></xsl:for-each></copy>
      <p:copy-of><xsl:copy-of select="$n[name() ne '']"/></p:copy-of>
      <xsl:element name="sequence" namespace="urn:d"><xsl:sequence select="$n"/></xsl:element>
      <after-attribute><xsl:sequence select="/*/@at, $n[name() = 'q']"/></after-attribute>
      <attribute-prefix>
        <xsl:attribute name="q:z" namespace="urn:other" select="1"/>
        <xsl:sequence select="$n[name() = 'q']"/>
      </attribute-prefix>
      <after-empty><xsl:sequence select="'', $n[name() = 'q']"/></after-empty>
      <xml><xsl:copy-of select="$n[name() = 'xml']"/></xml>
      <array><xsl:sequence select="[$n[name() = 'q'], 3]"/></array>
      <no-namespaces><xsl:copy-of select="$n[name() = 'q']" copy-namespaces="no"/></no-namespaces>
      <xsl:for-each select="$n[name() = 'q']"><body><xsl:copy copy-namespaces="no">x<b/></xsl:copy></body></xsl:for-each>
      <xsl:element name="p:z" namespace="urn:zz"><xsl:sequence select="/*/namespace::p"/></xsl:element>
      <inherit><xsl:sequence select="/*/namespace::p"/><i/></inherit>
      <on-empty><xsl:sequence select="/*/namespace::p"/><xsl:on-empty>E</xsl:on-empty></on-empty>
      <on-non-empty><xsl:sequence select="/*/namespace::p"/><xsl:on-non-empty>NE</xsl:on-non-empty></on-non-empty>
      <where-populated>
        <xsl:where-populated><xsl:sequence select="/*/namespace::p"/></xsl:where-populated>
        <xsl:where-populated><e><xsl:sequence select="/*/namespace::p"/></e></xsl:where-populated>
      </where-populated>
      <atomic>
        <xsl:sequence select="string(/*/@none)"/>
        <xsl:copy select="/*/namespace::p"/>
        <xsl:sequence select="'text'"/>
      </atomic>
      <atomic-namespace>
        <xsl:sequence select="''"/>
        <xsl:namespace name="p" select="'urn:p'"/>
        <xsl:sequence select="'text'"/>
      </atomic-namespace>
      <try>
        <xsl:try><xsl:sequence select="/*/namespace::p"/><xsl:catch errors="*">c</xsl:catch></xsl:try>
      </try>
      <text>
        <xsl:value-of><xsl:namespace name="p" select="'urn:p'"/><xsl:text>x</xsl:text></xsl:value-of>
        <xsl:comment><xsl:sequence select="/*/namespace::p"/></xsl:comment>
      </text>
      <xsl:apply-templates select="/*/*[1]" mode="identity"/>
    </out>
  </xsl:template>
  <xsl:template match="d:b" mode="identity">
    <xsl:copy copy-namespaces="no"><xsl:apply-templates select="namespace::q, @*, node()" mode="#current"/></xsl:copy>
  </xsl:template>
</xsl:stylesheet>
