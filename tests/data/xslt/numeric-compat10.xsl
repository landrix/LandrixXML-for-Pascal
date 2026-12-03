<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="xs f">
<!-- xs:numeric in backwards compatible processing: a parameter of that
     type takes number() of the first item (as xs:double does), the
     constructor the first item, cast unchanged -->
<xsl:function name="f:t" as="xs:numeric?">
  <xsl:param name="n" as="xs:numeric?"/>
  <xsl:sequence select="$n"/>
</xsl:function>
<xsl:template match="/">
  <out>
    <a><xsl:value-of select="f:t('12')"/></a>
    <b><xsl:value-of select="f:t(true())"/></b>
    <c><xsl:value-of select="f:t(())"/></c>
    <d><xsl:value-of select="f:t(('5', '6'))"/></d>
    <e><xsl:value-of select="f:t('abc')"/></e>
    <g><xsl:value-of select="f:t(xs:date('2020-01-01'))"/></g>
    <h><xsl:value-of select="f:t(7) instance of xs:integer"/></h>
    <i><xsl:value-of select="f:t(/*)"/></i>
    <j><xsl:value-of select="xs:numeric((1, 2))"/></j>
    <k><xsl:value-of select="xs:numeric(('3', 'x'))"/></k>
    <l><xsl:value-of select="xs:numeric((2, 'x')) instance of xs:integer"/></l>
    <m><xsl:value-of select="string(xs:numeric(()))"/></m>
    <n><xsl:value-of select="xs:numeric(/*) instance of xs:double"/></n>
  </out>
</xsl:template>
</xsl:stylesheet>
