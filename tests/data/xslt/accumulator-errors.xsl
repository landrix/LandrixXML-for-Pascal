<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  xmlns:a="urn:acc" exclude-result-prefixes="#all">
<!-- the errors of accumulator-before() and accumulator-after() (XSLT 3.0 18.2.6): XTDE3340 for a
     name that is none or names no accumulator, XTDE3350 without a context item, XTTE3360 for an
     attribute or an atomic value, XTDE3400 for an accumulator that needs its own values; an
     error of a rule or of the initial value comes with every call for the tree, also for a
     node before the failing one (18.2.5 asks for it where the value depends on the error) -->
<xsl:accumulator name="fig" as="xs:integer" initial-value="0">
  <xsl:accumulator-rule match="chap" select="0"/>
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
</xsl:accumulator>
<xsl:accumulator name="self" initial-value="0">
  <xsl:accumulator-rule match="*" select="$value + accumulator-before('self')"/>
</xsl:accumulator>
<xsl:accumulator name="one" initial-value="0">
  <xsl:accumulator-rule match="*" select="$value + accumulator-before('two')"/>
</xsl:accumulator>
<xsl:accumulator name="two" initial-value="0">
  <xsl:accumulator-rule match="*" select="$value + accumulator-before('one')"/>
</xsl:accumulator>
<xsl:accumulator name="rule" initial-value="0">
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
  <xsl:accumulator-rule match="fig[@alt = 'c']" select="$value div 0"/>
</xsl:accumulator>
<xsl:accumulator name="initial" initial-value="1 div 0">
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
</xsl:accumulator>
<xsl:mode use-accumulators="#all"/>
<xsl:function name="a:absent"><xsl:sequence select="accumulator-after('fig')"/></xsl:function>
<xsl:param name="name" select="'fig'"/>
<xsl:template match="/">
  <out>
    <ok><xsl:value-of select="accumulator-after($name)"/></ok>
    <unknown><xsl:try><xsl:value-of select="accumulator-after(concat($name, 's'))"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></unknown>
    <no-name><xsl:try><xsl:value-of select="accumulator-before(concat('1', $name))"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></no-name>
    <prefix><xsl:try><xsl:value-of select="accumulator-before(concat('zz:', $name))"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></prefix>
    <attribute><xsl:try><xsl:value-of select="(//@alt)[1]/accumulator-before($name)"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></attribute>
    <atomic><xsl:try><xsl:value-of select="(1, 2) ! accumulator-after($name)"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></atomic>
    <absent><xsl:try><xsl:value-of select="a:absent()"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></absent>
    <self><xsl:try><xsl:value-of select="accumulator-after('self')"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></self>
    <mutual><xsl:try><xsl:value-of select="accumulator-after('one')"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></mutual>
    <xsl:for-each select="/, //fig, /">
      <rule><xsl:try><xsl:value-of select="accumulator-before('rule')"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></rule>
    </xsl:for-each>
    <xsl:for-each select="/, //fig[1]">
      <initial><xsl:try><xsl:value-of select="accumulator-after('initial')"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></initial>
    </xsl:for-each>
  </out>
</xsl:template>
</xsl:stylesheet>
