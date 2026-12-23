<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="#all">
<!-- the error of an accumulator rule keeps its place in the stylesheet
     (the instruction of the rule, not the caller's) and its value for
     every call, also after another error -->
<xsl:output omit-xml-declaration="yes"/>
<xsl:mode use-accumulators="#all"/>
<xsl:accumulator name="a" initial-value="0">
  <xsl:accumulator-rule match="b">
    <xsl:value-of select="error(QName('', 'my'), 'text', count(//b))"/>
  </xsl:accumulator-rule>
</xsl:accumulator>
<xsl:accumulator name="m" initial-value="0">
  <xsl:accumulator-rule match="b">
    <xsl:message terminate="yes">stop</xsl:message>
  </xsl:accumulator-rule>
</xsl:accumulator>
<xsl:accumulator name="z" initial-value="0">
  <xsl:accumulator-rule match="b" select="error((), 'zero', 'v')"/>
</xsl:accumulator>
<xsl:template match="/">
  <out>
    <xsl:for-each select="//b, //b, //c">
      <e>
        <xsl:try select="accumulator-before('a')">
          <xsl:catch select="$err:code, $err:description, $err:value, $err:line-number"/>
        </xsl:try>
        <xsl:try select="accumulator-before('m')">
          <xsl:catch select="' message:', local-name-from-QName($err:code), $err:value/string()"/>
        </xsl:try>
        <xsl:try select="accumulator-before('z')">
          <xsl:catch select="' default:', $err:code, $err:value"/>
        </xsl:try>
        <xsl:try select="error((), 'other', 'x')">
          <xsl:catch select="' other:', $err:value"/>
        </xsl:try>
        <xsl:try>
          <xsl:message terminate="yes">other message</xsl:message>
          <xsl:catch select="' other:', $err:value/string()"/>
        </xsl:try>
      </e>
    </xsl:for-each>
  </out>
</xsl:template>
</xsl:stylesheet>
