<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="#all" expand-text="yes">
<!-- XSLT 3.0 5.3.4: a function item (a named function reference, one
     function-lookup() finds, a partial application) does not keep the
     additions of XSLT to the dynamic context: every dynamic call sees no
     current group, grouping key, merge group and merge key (an error),
     no current output URI (the empty sequence) and no captured substrings
     (the empty string). Making the item is no error, and a direct call
     beside it, also as an argument, sees the context. -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:variable name="fn" select="'http://www.w3.org/2005/xpath-functions'"/>
<xsl:template match="/">
<out>
  <xsl:for-each-group select="1 to 3" group-by=". mod 2">
    <group>
      <direct>{current-grouping-key()}: {current-group()}</direct>
      <argument>{for-each(current-group(), function($x) { $x * 10 })}</argument>
      <arity><xsl:try>{function-arity(current-group#0)}<xsl:catch>{$err:code}</xsl:catch></xsl:try></arity>
      <arity><xsl:try>{function-arity(current-grouping-key#0)}<xsl:catch>{$err:code}</xsl:catch></xsl:try></arity>
      <lookup><xsl:try>{exists(function-lookup(QName($fn, 'current-group'), 0))}<xsl:catch>{$err:code}</xsl:catch></xsl:try></lookup>
      <called><xsl:try>{current-group#0()}<xsl:catch>{$err:code}</xsl:catch></xsl:try></called>
      <called><xsl:try>{current-grouping-key#0()}<xsl:catch>{$err:code}</xsl:catch></xsl:try></called>
      <called><xsl:try>{function-lookup(QName($fn, 'current-grouping-key'), 0)()}<xsl:catch>{$err:code}</xsl:catch></xsl:try></called>
    </group>
  </xsl:for-each-group>
  <xsl:merge>
    <xsl:merge-source name="a" select="1, 2"><xsl:merge-key select="."/></xsl:merge-source>
    <xsl:merge-action>
      <merge>
        <direct>{current-merge-key()}: {current-merge-group()} {current-merge-group('a')}</direct>
        <argument>{for-each(current-merge-group(), function($x) { $x * 10 })}</argument>
        <arity>{function-arity(current-merge-group#0)} {function-arity(current-merge-group#1)} {function-arity(current-merge-key#0)}</arity>
        <called><xsl:try>{current-merge-group#0()}<xsl:catch>{$err:code}</xsl:catch></xsl:try></called>
        <called><xsl:try>{current-merge-group#1('a')}<xsl:catch>{$err:code}</xsl:catch></xsl:try></called>
        <called><xsl:try>{current-merge-key#0()}<xsl:catch>{$err:code}</xsl:catch></xsl:try></called>
        <partial><xsl:try>{current-merge-group(?)('a')}<xsl:catch>{$err:code}</xsl:catch></xsl:try></partial>
        <lookup><xsl:try>{function-lookup(QName($fn, 'current-merge-key'), 0)()}<xsl:catch>{$err:code}</xsl:catch></xsl:try></lookup>
      </merge>
    </xsl:merge-action>
  </xsl:merge>
  <uri>
    <direct>{count(current-output-uri())}</direct>
    <argument>{for-each(current-output-uri(), function($x) { ends-with($x, '/context-function-items.out') })}</argument>
    <called>{count(current-output-uri#0())}</called>
    <lookup>{count(function-lookup(QName($fn, 'current-output-uri'), 0)())}</lookup>
  </uri>
  <xsl:analyze-string select="'abc'" regex="(b)">
    <xsl:matching-substring>
      <regex>
        <direct>[{regex-group(1)}]</direct>
        <called>[{regex-group#1(1)}]</called>
        <partial>[{regex-group(?)(1)}]</partial>
        <lookup>[{function-lookup(QName($fn, 'regex-group'), 1)(1)}]</lookup>
        <each>[{for-each(1, regex-group#1)}]</each>
      </regex>
    </xsl:matching-substring>
  </xsl:analyze-string>
</out>
</xsl:template>
</xsl:stylesheet>
