<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:where-populated (XSLT 3.0): elements without children are dropped
     (attributes do not count; an empty text and an empty document make
     no child, two empty strings make a space), attributes,
     comments and text with an empty value, empty strings, empty maps and
     arrays of them; the example of XSLT 3.0 8.4.5; a copy without its
     namespaces and text without escaping in a kept element; the items
     kept in a sequence. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:p="urn:p" exclude-result-prefixes="#all">
  <xsl:output method="xml" indent="no"/>
  <xsl:template name="students">
    <xsl:param name="students" as="element()*"/>
    <div id="students">
      <xsl:where-populated>
        <table>
          <xsl:on-non-empty>
            <thead><tr><th>Name</th><th>Age</th></tr></thead>
          </xsl:on-non-empty>
          <xsl:where-populated>
            <tbody>
              <xsl:for-each select="$students">
                <tr><td><xsl:value-of select="name"/></td><td><xsl:value-of select="age"/></td></tr>
              </xsl:for-each>
            </tbody>
          </xsl:where-populated>
        </table>
      </xsl:where-populated>
      <xsl:on-empty>
        <p>There are no students</p>
      </xsl:on-empty>
    </div>
  </xsl:template>
  <xsl:template match="/">
    <xsl:variable name="emptydoc"><xsl:sequence select="()"/></xsl:variable>
    <out>
      <t1>
        <xsl:where-populated>
          <e1 a="1"/>
          <e2><xsl:value-of select="''"/></e2>
          <e3><xsl:copy-of select="$emptydoc"/><xsl:sequence select="$emptydoc"/></e3>
          <e4><xsl:sequence select="'', ''"/></e4>
          <e6><xsl:sequence select="doc/@n"/></e6>
          <e7><xsl:sequence select="doc/item[1]/text()"/></e7>
          <e8><xsl:attribute name="a" select="2"/></e8>
          <e9><xsl:sequence select="['', 'x']"/></e9>
        </xsl:where-populated>
      </t1>
      <t2>
        <xsl:where-populated>
          <xsl:attribute name="a" select="''"/>
          <xsl:attribute name="b" select="'b'"/>
          <xsl:comment/>
          <xsl:comment>c</xsl:comment>
          <xsl:value-of select="''"/>
          <xsl:sequence select="'', 'x', ''"/>
          <xsl:processing-instruction name="pi"/>
          <xsl:processing-instruction name="pi2" select="'v'"/>
        </xsl:where-populated>
      </t2>
      <t3>
        <xsl:call-template name="students">
          <xsl:with-param name="students" select="doc/student"/>
        </xsl:call-template>
        <xsl:call-template name="students">
          <xsl:with-param name="students" select="()"/>
        </xsl:call-template>
      </t3>
      <t4 xmlns:q="urn:q">
        <xsl:where-populated>
          <kept><xsl:copy-of select="doc/p:x" copy-namespaces="no"/></kept>
          <raw><xsl:value-of select="'&lt;b&gt;'" disable-output-escaping="yes"/></raw>
        </xsl:where-populated>
      </t4>
      <t5>
        <xsl:variable name="s" as="item()*">
          <xsl:where-populated>
            <xsl:sequence select="'', 1, map{}, map{'k': 1}, ['', ''], [0], $emptydoc"/>
            <e/>
            <f>x</f>
          </xsl:where-populated>
        </xsl:variable>
        <xsl:value-of select="count($s), $s[1], $s[2] instance of map(*), $s[3] instance of array(*), name($s[4])"
          separator="|"/>
      </t5>
      <t6>
        <xsl:where-populated>
          <a><b/></a>
          <xsl:where-populated><c/></xsl:where-populated>
        </xsl:where-populated>
      </t6>
    </out>
  </xsl:template>
</xsl:stylesheet>
